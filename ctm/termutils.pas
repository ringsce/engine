unit TermUtils;

{ ============================================================
  Terminal utilities for the CTM CLI Editor
  ------------------------------------------------------------
  Supports Linux, macOS Terminal.app, and iTerm2.

  macOS key mapping
  ─────────────────
  Option+Left      ESC b            → kkWordLeft
  Option+Right     ESC f            → kkWordRight
  Option+Backspace ESC + DEL(127)   → kkDelWordLeft
  Option+Delete    ESC [3;3~        → kkDelWordRight
  Cmd+Left         ESC [1;9D or ^A  → kkHome  (line start)
  Cmd+Right        ESC [1;9C or ^E  → kkEnd   (line end)
  Cmd+Up           ESC [1;9A        → kkPageUp
  Cmd+Down         ESC [1;9B        → kkPageDown
  Ctrl+Left        ESC [1;5D        → kkWordLeft
  Ctrl+Right       ESC [1;5C        → kkWordRight
  Fn+Delete        ESC [3~          → kkDelete  (forward delete)
  ============================================================ }

{$mode objfpc}{$H+}

interface

uses
  SysUtils
  {$ifdef unix}, BaseUnix, UnixType, Termio {$endif};

type
  TKeyKind = (
    kkNone,
    kkChar,           // printable character → .Ch
    kkCtrl,           // Ctrl+letter         → .Ch  e.g. Ctrl+S = 'S'
    { Arrow keys }
    kkUp, kkDown,
    kkLeft, kkRight,
    { Word navigation (Option/Alt/Ctrl + arrow) }
    kkWordLeft,       // Option+Left  / Ctrl+Left
    kkWordRight,      // Option+Right / Ctrl+Right
    { Line / page }
    kkHome, kkEnd,
    kkPageUp, kkPageDown,
    { Delete }
    kkBackspace,      // Backspace (DEL 127 on macOS/Linux)
    kkDelete,         // Forward delete (Fn+Delete / Del key)
    kkDelWordLeft,    // Option+Backspace — delete word left
    kkDelWordRight,   // Option+Delete   — delete word right
    { Whitespace }
    kkEnter, kkTab,
    kkEscape,
    { Function keys }
    kkF1, kkF2, kkF3, kkF4,
    kkF5, kkF10, kkF12,
    kkUnknown
  );

  TEditorKey = record
    Kind : TKeyKind;
    Ch   : Char;
  end;

{ ---- Terminal init / cleanup ---- }
procedure TermInit;
procedure TermDone;

{ ---- Input ---- }
function  ReadKey: TEditorKey;

{ ---- Screen geometry ---- }
procedure GetTermSize(out W, H: Integer);

{ ---- Cursor / screen ---- }
procedure GotoXY(Col, Row: Integer);
procedure HideCursor;
procedure ShowCursor;
procedure ClearScreen;
procedure ClearToEOL;

{ ---- ANSI 24-bit colour ---- }
function  FgColor(R, G, B: Byte): string;
function  BgColor(R, G, B: Byte): string;
function  Bold: string;
function  Italic: string;
function  ResetAttr: string;
function  FgHex(const Hex: string): string;
function  BgHex(const Hex: string): string;
procedure WriteColor(const S, FgANSI: string; IsBold: Boolean = False;
                     IsItalic: Boolean = False);

implementation

{$ifdef unix}
var
  OldTermIOS: TermIOS;
  RawMode   : Boolean = False;

procedure TermInit;
var New: TermIOS;
begin
  if RawMode then Exit;
  TcGetAttr(StdInputHandle, OldTermIOS);
  New := OldTermIOS;
  New.c_iflag := New.c_iflag and
    not (IGNBRK or BRKINT or PARMRK or ISTRIP or
         INLCR  or IGNCR  or ICRNL  or IXON);
  New.c_oflag := New.c_oflag and not OPOST;
  New.c_lflag := New.c_lflag and
    not (ECHO or ECHONL or ICANON or ISIG or IEXTEN);
  New.c_cflag := (New.c_cflag and not (CSIZE or PARENB)) or CS8;
  New.c_cc[VMIN]  := 1;
  New.c_cc[VTIME] := 0;
  TcSetAttr(StdInputHandle, TCSAFLUSH, New);
  RawMode := True;
end;

procedure TermDone;
begin
  if not RawMode then Exit;
  TcSetAttr(StdInputHandle, TCSAFLUSH, OldTermIOS);
  RawMode := False;
end;

function TryReadByte(out B: Byte; TimeoutMs: Integer = 80): Boolean;
var
  FDS: TFDSet;
  TV : TimeVal;
  N  : Integer;
begin
  fpFD_ZERO(FDS);
  fpFD_SET(StdInputHandle, FDS);
  TV.tv_sec  := 0;
  TV.tv_usec := TimeoutMs * 1000;
  N := fpSelect(StdInputHandle + 1, @FDS, nil, nil, @TV);
  if N > 0 then
  begin
    fpRead(StdInputHandle, B, 1);
    Result := True;
  end
  else
    Result := False;
end;

{ ----------------------------------------------------------------
  CSI sequence parser  (ESC [ already consumed, B3 = next byte)
  Handles modifier suffixes: ESC [ 1 ; <mod> <letter>
  ---------------------------------------------------------------- }
function ParseCSI(B3: Byte): TEditorKey;
var
  B4, B5, B6: Byte;
  Mod_: Byte;

  function RB: Byte;
  begin
    if not TryReadByte(Result) then Result := 0;
  end;

begin
  Result.Kind := kkUnknown;
  Result.Ch   := #0;
  B4 := 0; B5 := 0; B6 := 0; Mod_ := 0;

  case B3 of
    Ord('A'): Result.Kind := kkUp;
    Ord('B'): Result.Kind := kkDown;
    Ord('C'): Result.Kind := kkRight;
    Ord('D'): Result.Kind := kkLeft;
    Ord('H'): Result.Kind := kkHome;
    Ord('F'): Result.Kind := kkEnd;

    { ESC [ 1 ; <mod> <letter> }
    Ord('1'):
    begin
      B4 := RB;
      if B4 = Ord(';') then
      begin
        B5   := RB;
        B6   := RB;
        Mod_ := B5 - Ord('0');
        case B6 of
          Ord('A'):
            { Cmd+Up=9  Shift+Up=2 → PageUp / Up }
            if Mod_ = 9 then Result.Kind := kkPageUp
            else             Result.Kind := kkUp;
          Ord('B'):
            if Mod_ = 9 then Result.Kind := kkPageDown
            else             Result.Kind := kkDown;
          Ord('C'):
            { 3=Option  5=Ctrl  9=Cmd → word-right or line-end }
            if Mod_ = 9 then Result.Kind := kkEnd
            else             Result.Kind := kkWordRight;
          Ord('D'):
            if Mod_ = 9 then Result.Kind := kkHome
            else             Result.Kind := kkWordLeft;
          Ord('H'): Result.Kind := kkHome;
          Ord('F'): Result.Kind := kkEnd;
          Ord('P'): Result.Kind := kkF1;
          Ord('Q'): Result.Kind := kkF2;
          Ord('R'): Result.Kind := kkF3;
          Ord('S'): Result.Kind := kkF4;
        end;
      end
      else
      begin
        case B4 of
          Ord('~'): Result.Kind := kkHome;
          Ord('1'): begin RB; Result.Kind := kkF1; end;
          Ord('2'): begin RB; Result.Kind := kkF2; end;
          Ord('3'): begin RB; Result.Kind := kkF3; end;
          Ord('4'): begin RB; Result.Kind := kkF4; end;
          Ord('5'): begin RB; Result.Kind := kkF5; end;
        end;
      end;
    end;

    Ord('2'):
    begin
      B4 := RB;
      if B4 = Ord('1') then begin RB; Result.Kind := kkF10; end;
    end;

    Ord('3'):
    begin
      B4 := RB;
      case B4 of
        Ord('~'): Result.Kind := kkDelete;       { Fn+Delete }
        Ord(';'):
        begin
          { ESC [ 3 ; <mod> ~  — Option+Delete on macOS = kkDelWordRight }
          B5 := RB;  { modifier digit }
          B6 := RB;  { should be '~' }
          if B6 = Ord('~') then
            Result.Kind := kkDelWordRight;
        end;
      end;
    end;

    Ord('4'): begin B4 := RB; if B4 = Ord('~') then Result.Kind := kkEnd; end;
    Ord('5'): begin B4 := RB; if B4 = Ord('~') then Result.Kind := kkPageUp; end;
    Ord('6'): begin B4 := RB; if B4 = Ord('~') then Result.Kind := kkPageDown; end;
  end;
end;

{ ----------------------------------------------------------------
  ReadKey — main entry point
  ---------------------------------------------------------------- }
function ReadKey: TEditorKey;
var
  B, B2, B3: Byte;
begin
  Result.Kind := kkNone;
  Result.Ch   := #0;
  B2 := 0; B3 := 0;

  fpRead(StdInputHandle, B, 1);

  case B of
    9 : Result.Kind := kkTab;
    13: Result.Kind := kkEnter;

    { DEL byte = Backspace on macOS and modern Linux }
    127: Result.Kind := kkBackspace;

    { Ctrl codes 1..26 (except Tab=9, CR=13) }
    1..8, 10..12, 14..26:
    begin
      case B of
        { macOS Terminal sends ^A / ^E when Cmd+Left / Cmd+Right pressed }
        1: Result.Kind := kkHome;
        5: Result.Kind := kkEnd;
        else
        begin
          Result.Kind := kkCtrl;
          Result.Ch   := Char(Ord('A') + B - 1);
        end;
      end;
    end;

    { ESC or escape sequence }
    27:
    begin
      if not TryReadByte(B2) then
      begin
        Result.Kind := kkEscape;
        Exit;
      end;

      case B2 of
        Ord('['):
        begin
          if not TryReadByte(B3) then begin Result.Kind := kkUnknown; Exit; end;
          Result := ParseCSI(B3);
        end;

        Ord('O'):
        begin
          if not TryReadByte(B3) then begin Result.Kind := kkUnknown; Exit; end;
          case B3 of
            Ord('P'): Result.Kind := kkF1;
            Ord('Q'): Result.Kind := kkF2;
            Ord('R'): Result.Kind := kkF3;
            Ord('S'): Result.Kind := kkF4;
            Ord('H'): Result.Kind := kkHome;
            Ord('F'): Result.Kind := kkEnd;
            else      Result.Kind := kkUnknown;
          end;
        end;

        { ── macOS Option+key ──────────────────────────────────
          These are readline/emacs-style meta sequences that
          Terminal.app and iTerm2 send for Option+letter.       }
        Ord('b'): Result.Kind := kkWordLeft;      { Option+Left  }
        Ord('f'): Result.Kind := kkWordRight;     { Option+Right }

        { Option+Backspace → ESC + DEL(127) }
        127:      Result.Kind := kkDelWordLeft;

        { Double-ESC }
        27: Result.Kind := kkEscape;

        else Result.Kind := kkUnknown;
      end;
    end;

    32..126:
    begin
      Result.Kind := kkChar;
      Result.Ch   := Char(B);
    end;

    else Result.Kind := kkUnknown;
  end;
end;

procedure GetTermSize(out W, H: Integer);
var WS: TWinSize;
begin
  W := 80; H := 24;
  if FpIoCtl(StdOutputHandle, TIOCGWINSZ, @WS) = 0 then
  begin
    if WS.ws_col > 0 then W := WS.ws_col;
    if WS.ws_row > 0 then H := WS.ws_row;
  end;
end;

{$else}

procedure TermInit;  begin end;
procedure TermDone;  begin end;
function ReadKey: TEditorKey; begin Result.Kind := kkNone; Result.Ch := #0; end;
procedure GetTermSize(out W, H: Integer); begin W := 80; H := 24; end;

{$endif}

procedure GotoXY(Col, Row: Integer); begin Write(#27'[', Row, ';', Col, 'H'); end;
procedure HideCursor; begin Write(#27'[?25l'); end;
procedure ShowCursor;  begin Write(#27'[?25h'); end;
procedure ClearScreen; begin Write(#27'[2J'); GotoXY(1, 1); end;
procedure ClearToEOL;  begin Write(#27'[K');  end;

function FgColor(R, G, B: Byte): string;
begin Result := Format(#27'[38;2;%d;%d;%dm', [R, G, B]); end;

function BgColor(R, G, B: Byte): string;
begin Result := Format(#27'[48;2;%d;%d;%dm', [R, G, B]); end;

function Bold: string;      begin Result := #27'[1m'; end;
function Italic: string;    begin Result := #27'[3m'; end;
function ResetAttr: string; begin Result := #27'[0m'; end;

function HexToRGB(const Hex: string; out R, G, B: Byte): Boolean;
begin
  Result := False;
  if Length(Hex) < 7 then Exit;
  try
    R := StrToInt('$' + Copy(Hex, 2, 2));
    G := StrToInt('$' + Copy(Hex, 4, 2));
    B := StrToInt('$' + Copy(Hex, 6, 2));
    Result := True;
  except end;
end;

function FgHex(const Hex: string): string;
var R, G, B: Byte;
begin if HexToRGB(Hex, R, G, B) then Result := FgColor(R, G, B) else Result := ''; end;

function BgHex(const Hex: string): string;
var R, G, B: Byte;
begin if HexToRGB(Hex, R, G, B) then Result := BgColor(R, G, B) else Result := ''; end;

procedure WriteColor(const S, FgANSI: string; IsBold, IsItalic: Boolean);
begin
  Write(FgANSI);
  if IsBold   then Write(Bold);
  if IsItalic then Write(Italic);
  Write(S, ResetAttr);
end;

end.
