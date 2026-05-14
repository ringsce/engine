unit KFrmPlugin;

(* ============================================================
  KFrmPlugin — Kayte Form (.kfrm) UI system for CTM Interpreter
  --------------------------------------------------------------
  Parses declarative .kfrm files, registers window definitions,
  and renders interactive TUI forms in the terminal using
  TermUtils (raw mode, ANSI 24-bit colour).

  .kfrm file format
  -----------------
    Window LoginWindow {
        title:   "Login"

        Label titleLabel {
            text:  "Please Login"
            x: 4   y: 2
            color: cyan
        }
        Input usernameInput {
            placeholder: "Enter username"
            x: 4   y: 4   width: 30
        }
        Input passwordInput {
            type:        password
            placeholder: "Enter password"
            x: 4   y: 6   width: 30
        }
        Button loginButton {
            text:    "Login"
            x: 4   y: 8
            onClick: handleLogin
        }
        Label messageLabel {
            text:  ""
            x: 4   y: 10
            color: red
        }
    }

  CTM built-in functions registered
  -----------------------------------
    createWindow(name)     -> window handle (integer)
    getValue(widgetId)     -> string
    setValue(widgetId, v)  -> void
    closeWindow()          -> void
    authenticate(u, p)     -> 0 (stub — user overrides with function)
    showMainApp()          -> void (stub)

  Method dispatch (via method table in ctminterpreter.lpr)
  ---------------------------------------------------------
    window.show()          -> runs the interactive TUI loop
    window.hide()          -> hides (no-op in terminal)
    window.setTitle(str)   -> updates title bar
    window.close()         -> alias for closeWindow()
  ============================================================ *)

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, CTMPluginAPI, PluginManager, TermUtils;

(* ---- Widget ---- *)
const
  MAX_KFRM_WIDGETS  = 64;
  MAX_KFRM_WINDOWS  = 32;

type
  TKFrmWidgetKind = (
    wkUnknown,
    wkLabel,
    wkInput,
    wkButton,
    wkCheckbox
  );

  TKFrmWidget = record
    Kind        : TKFrmWidgetKind;
    Id          : string;
    Text        : string;
    Value       : string;    (* current runtime value *)
    Placeholder : string;
    X, Y, W     : Integer;
    IsPassword  : Boolean;
    OnClick     : string;    (* CTM function name *)
    Color       : string;    (* label colour: '' | red | green | cyan | yellow *)
  end;

  TKFrmWinDef = record
    WinName  : string;
    Title    : string;
    Widgets  : array[0..MAX_KFRM_WIDGETS - 1] of TKFrmWidget;
    WCount   : Integer;
  end;

(* ---- Global registries ---- *)
var
  GKFrmWindows  : array[0..MAX_KFRM_WINDOWS - 1] of TKFrmWinDef;
  GKFrmWinCount : Integer;
  GKFrmActive   : Integer;  (* index of currently displayed window, or -1 *)

(* ---- Public API ---- *)

(* Parse and register all Window blocks in a .kfrm file *)
procedure KFrmLoadFile(const FileName: string);

(* Find a window definition by name; returns -1 if not found *)
function  KFrmFindWindow(const WinName: string): Integer;

(* Run the interactive TUI loop for window at index WIdx *)
procedure KFrmShowWindow(WIdx: Integer);

(* Get / set widget value in the active window *)
function  KFrmGetValue(const WidgetId: string): string;
procedure KFrmSetValue(const WidgetId, Value: string);

(* ---- Method dispatch entry point (called by ctminterpreter.lpr) ---- *)

(* Dispatch a method call:  handle.method(args)
   handle is a TCTMValue with IsArray=False carrying a window index.
   Returns the method result. *)
type
  TMethodFn = function(const Self_: TCTMValue;
                       const Args: array of TCTMValue): TCTMValue;

const
  MAX_METHODS = 32;

type
  TMethodEntry = record
    MethodName : string;
    Fn         : TMethodFn;
  end;

var
  GMethods     : array[0..MAX_METHODS - 1] of TMethodEntry;
  GMethodCount : Integer;

procedure RegisterMethod(const MethodName: string; Fn: TMethodFn);
function  MethodFind(const MethodName: string): Integer;
function  DispatchMethod(const Self_: TCTMValue; const MethodName: string;
                         const Args: array of TCTMValue): TCTMValue;

(* ---- Button callback — set by ctminterpreter to bridge onClick to CTM ---- *)
type
  TKFrmCallbackFn = procedure(const FuncName: string);

procedure KFrmSetCallback(Fn: TKFrmCallbackFn);

implementation

uses
  Math;

(* ============================================================
  .kfrm lexer
  ============================================================ *)

type
  TKFrmTokKind = (
    kfEOF, kfIdent, kfString, kfInteger, kfColon, kfLBrace, kfRBrace
  );

  TKFrmTok = record
    Kind  : TKFrmTokKind;
    Value : string;
  end;

  TKFrmLexer = class
  private
    FSrc : string;
    FPos : Integer;
    function  Ch: Char;
    procedure Adv;
    procedure SkipWS;
  public
    constructor Create(const Src: string);
    function    Next: TKFrmTok;
  end;

constructor TKFrmLexer.Create(const Src: string);
begin
  FSrc := Src; FPos := 1;
end;

function TKFrmLexer.Ch: Char;
begin
  if FPos <= Length(FSrc) then Result := FSrc[FPos] else Result := #0;
end;

procedure TKFrmLexer.Adv;
begin
  Inc(FPos);
end;

procedure TKFrmLexer.SkipWS;
begin
  while Ch in [' ', #9, #10, #13] do Adv;
  (* Comments: # or // to end of line *)
  if (Ch = '#') or ((Ch = '/') and (FPos < Length(FSrc)) and (FSrc[FPos+1] = '/')) then
  begin
    while not (Ch in [#0, #10, #13]) do Adv;
    SkipWS;
  end;
end;

function TKFrmLexer.Next: TKFrmTok;
var T: string;
begin
  SkipWS;
  Result.Value := '';
  if Ch = #0 then begin Result.Kind := kfEOF; Exit; end;
  if Ch = '{' then begin Result.Kind := kfLBrace; Result.Value := '{'; Adv; Exit; end;
  if Ch = '}' then begin Result.Kind := kfRBrace; Result.Value := '}'; Adv; Exit; end;
  if Ch = ':' then begin Result.Kind := kfColon;  Result.Value := ':'; Adv; Exit; end;

  (* String literal *)
  if Ch = '"' then
  begin
    Adv; T := '';
    while (Ch <> #0) and (Ch <> '"') do
    begin
      if (Ch = '\') and (FPos < Length(FSrc)) then
      begin
        Adv;
        case Ch of
          'n': T := T + #10;
          't': T := T + #9;
          else T := T + Ch;
        end;
      end
      else T := T + Ch;
      Adv;
    end;
    if Ch = '"' then Adv;
    Result.Kind := kfString; Result.Value := T;
    Exit;
  end;

  (* Integer *)
  if Ch in ['0'..'9'] then
  begin
    T := '';
    while Ch in ['0'..'9'] do begin T := T + Ch; Adv; end;
    Result.Kind := kfInteger; Result.Value := T;
    Exit;
  end;

  (* Identifier *)
  if Ch in ['A'..'Z', 'a'..'z', '_'] then
  begin
    T := '';
    while Ch in ['A'..'Z', 'a'..'z', '0'..'9', '_'] do begin T := T + Ch; Adv; end;
    Result.Kind := kfIdent; Result.Value := T;
    Exit;
  end;

  (* Unrecognised — skip *)
  Adv;
  Result := Next;
end;

(* ============================================================
  .kfrm parser
  ============================================================ *)

procedure ParseWidget(Lex: TKFrmLexer; var W: TKFrmWidget; const Kind: TKFrmWidgetKind);
var
  Tok, ValTok: TKFrmTok;
  PropName   : string;
begin
  W.Kind     := Kind;
  W.X := 2; W.Y := 2; W.W := 24;
  W.IsPassword := False;
  W.Color    := '';

  (* Read widget id *)
  Tok := Lex.Next;
  if Tok.Kind = kfIdent then
    W.Id := Tok.Value;

  (* Consume '{' *)
  Tok := Lex.Next;
  if Tok.Kind <> kfLBrace then Exit;

  Tok := Lex.Next;
  while (Tok.Kind <> kfRBrace) and (Tok.Kind <> kfEOF) do
  begin
    if Tok.Kind = kfIdent then
    begin
      PropName := LowerCase(Tok.Value);
      (* consume ':' *)
      ValTok := Lex.Next;
      if ValTok.Kind = kfColon then
        ValTok := Lex.Next;

      if PropName = 'text'        then W.Text        := ValTok.Value
      else if PropName = 'value'  then W.Value       := ValTok.Value
      else if PropName = 'placeholder' then W.Placeholder := ValTok.Value
      else if PropName = 'x'      then W.X           := StrToIntDef(ValTok.Value, 2)
      else if PropName = 'y'      then W.Y           := StrToIntDef(ValTok.Value, 2)
      else if PropName = 'width'  then W.W           := StrToIntDef(ValTok.Value, 24)
      else if PropName = 'w'      then W.W           := StrToIntDef(ValTok.Value, 24)
      else if PropName = 'onclick' then W.OnClick    := ValTok.Value
      else if PropName = 'color'  then W.Color       := LowerCase(ValTok.Value)
      else if PropName = 'colour' then W.Color       := LowerCase(ValTok.Value)
      else if PropName = 'type'   then
        W.IsPassword := (LowerCase(ValTok.Value) = 'password');
    end;
    Tok := Lex.Next;
  end;
end;

procedure ParseWindow(Lex: TKFrmLexer; var Win: TKFrmWinDef);
var
  Tok : TKFrmTok;
  Kind: TKFrmWidgetKind;
  KW  : string;
  D   : Integer;
  T2  : TKFrmTok;
begin
  Win.WCount := 0;
  Win.Title  := '';

  (* Window name *)
  Tok := Lex.Next;
  if Tok.Kind = kfIdent then Win.WinName := Tok.Value;

  (* '{' *)
  Tok := Lex.Next;
  if Tok.Kind <> kfLBrace then Exit;

  Tok := Lex.Next;
  while (Tok.Kind <> kfRBrace) and (Tok.Kind <> kfEOF) do
  begin
    if Tok.Kind = kfIdent then
    begin
      KW := LowerCase(Tok.Value);

      (* Window-level properties *)
      if KW = 'title' then
      begin
        Tok := Lex.Next; (* colon *)
        if Tok.Kind = kfColon then Tok := Lex.Next;
        Win.Title := Tok.Value;
      end

      (* Widget blocks *)
      else
      begin
        Kind := wkUnknown;
        if KW = 'label'    then Kind := wkLabel
        else if KW = 'input'   then Kind := wkInput
        else if KW = 'button'  then Kind := wkButton
        else if KW = 'checkbox' then Kind := wkCheckbox;

        if (Kind <> wkUnknown) and (Win.WCount < MAX_KFRM_WIDGETS) then
        begin
          FillChar(Win.Widgets[Win.WCount], SizeOf(TKFrmWidget), 0);
          ParseWidget(Lex, Win.Widgets[Win.WCount], Kind);
          Inc(Win.WCount);
        end
        else
        begin
          (* Skip unknown block — scan to matching '}' *)
          D  := 0;
          T2 := Lex.Next;
          while (T2.Kind <> kfEOF) do
          begin
            if T2.Kind = kfLBrace then Inc(D);
            if T2.Kind = kfRBrace then
            begin
              if D = 0 then Break;
              Dec(D);
            end;
            T2 := Lex.Next;
          end;
        end;
      end;
    end;
    Tok := Lex.Next;
  end;
end;

(* ============================================================
  File loader
  ============================================================ *)

procedure KFrmLoadFile(const FileName: string);
var
  SL  : TStringList;
  Lex : TKFrmLexer;
  Tok : TKFrmTok;
begin
  if not FileExists(FileName) then
    raise Exception.Create('[kfrm] File not found: ' + FileName);

  SL := TStringList.Create;
  try
    SL.LoadFromFile(FileName);
    Lex := TKFrmLexer.Create(SL.Text);
    try
      Tok := Lex.Next;
      while Tok.Kind <> kfEOF do
      begin
        if (Tok.Kind = kfIdent) and (LowerCase(Tok.Value) = 'window') then
        begin
          if GKFrmWinCount >= MAX_KFRM_WINDOWS then
            raise Exception.Create('[kfrm] Window limit reached');
          FillChar(GKFrmWindows[GKFrmWinCount], SizeOf(TKFrmWinDef), 0);
          ParseWindow(Lex, GKFrmWindows[GKFrmWinCount]);
          Inc(GKFrmWinCount);
        end;
        Tok := Lex.Next;
      end;
    finally
      Lex.Free;
    end;
  finally
    SL.Free;
  end;
end;

function KFrmFindWindow(const WinName: string): Integer;
var I: Integer;
begin
  for I := 0 to GKFrmWinCount - 1 do
    if GKFrmWindows[I].WinName = WinName then Exit(I);
  Result := -1;
end;

(* ============================================================
  Runtime value accessors
  ============================================================ *)

function KFrmGetValue(const WidgetId: string): string;
var I: Integer;
begin
  Result := '';
  if GKFrmActive < 0 then Exit;
  for I := 0 to GKFrmWindows[GKFrmActive].WCount - 1 do
    if GKFrmWindows[GKFrmActive].Widgets[I].Id = WidgetId then
    begin
      Result := GKFrmWindows[GKFrmActive].Widgets[I].Value;
      Exit;
    end;
end;

procedure KFrmSetValue(const WidgetId, Value: string);
var I: Integer;
begin
  if GKFrmActive < 0 then Exit;
  for I := 0 to GKFrmWindows[GKFrmActive].WCount - 1 do
    if GKFrmWindows[GKFrmActive].Widgets[I].Id = WidgetId then
    begin
      GKFrmWindows[GKFrmActive].Widgets[I].Value := Value;
      if GKFrmWindows[GKFrmActive].Widgets[I].Kind = wkLabel then
        GKFrmWindows[GKFrmActive].Widgets[I].Text := Value;
      Exit;
    end;
end;

(* ============================================================
  TUI Renderer
  ============================================================ *)

const
  (* Monokai-inspired terminal palette *)
  C_BG_WIN   = '#1e1e2e';   (* window background *)
  C_BG_BAR   = '#313244';   (* title bar *)
  C_FG_TITLE = '#cdd6f4';   (* title text *)
  C_FG_LABEL = '#a6adc8';   (* label text *)
  C_FG_INPUT = '#cdd6f4';   (* input text *)
  C_BG_INPUT = '#45475a';   (* input background *)
  C_BG_FOCUS = '#585b70';   (* focused input background *)
  C_FG_BTN   = '#1e1e2e';   (* button text *)
  C_BG_BTN   = '#89b4fa';   (* button background *)
  C_BG_BTNF  = '#74c7ec';   (* focused button background *)
  C_FG_RED   = '#f38ba8';
  C_FG_GREEN = '#a6e3a1';
  C_FG_CYAN  = '#89dceb';
  C_FG_YELL  = '#f9e2af';

  BORDER_H = 1;   (* rows: 1 title bar + 1 padding top + 1 padding bot *)
  BORDER_V = 2;   (* cols: 1 left pad + 1 right pad *)

procedure DrawBorder(WinX, WinY, WinW, WinH: Integer; const Title: string);
var
  I   : Integer;
  Ttl : string;
begin
  (* Title bar *)
  GotoXY(WinX, WinY);
  Write(BgHex(C_BG_BAR) + FgHex(C_FG_TITLE) + Bold);
  Write(StringOfChar(' ', WinW));
  GotoXY(WinX + 2, WinY);
  Ttl := ' ' + Title + ' ';
  if Length(Ttl) > WinW - 4 then Ttl := Copy(Ttl, 1, WinW - 4);
  Write(Ttl);
  Write(ResetAttr);

  (* Window body background *)
  for I := WinY + 1 to WinY + WinH do
  begin
    GotoXY(WinX, I);
    Write(BgHex(C_BG_WIN) + StringOfChar(' ', WinW) + ResetAttr);
  end;

  (* Hint row at bottom *)
  GotoXY(WinX, WinY + WinH + 1);
  Write(BgHex(C_BG_BAR) + FgHex('#6c7086'));
  Write(StringOfChar(' ', WinW));
  GotoXY(WinX + 2, WinY + WinH + 1);
  Write(' Tab=next  Enter=activate  Esc=close ');
  Write(ResetAttr);
end;

function ColorHex(const ColorName: string): string;
begin
  if ColorName = 'red'    then Result := C_FG_RED
  else if ColorName = 'green' then Result := C_FG_GREEN
  else if ColorName = 'cyan'  then Result := C_FG_CYAN
  else if ColorName = 'yellow' then Result := C_FG_YELL
  else Result := C_FG_LABEL;
end;

procedure DrawWidget(const W: TKFrmWidget; OffX, OffY: Integer;
                     Focused: Boolean);
var
  DispVal : string;
  I       : Integer;
  WW      : Integer;
  PH      : string;
begin
  WW := Max(W.W, 4);
  case W.Kind of
    wkLabel:
    begin
      GotoXY(OffX + W.X, OffY + W.Y);
      Write(BgHex(C_BG_WIN) + FgHex(ColorHex(W.Color)));
      Write(W.Text + ResetAttr);
    end;

    wkInput:
    begin
      (* Input box *)
      GotoXY(OffX + W.X, OffY + W.Y);
      if Focused then
        Write(BgHex(C_BG_FOCUS) + FgHex(C_FG_INPUT))
      else
        Write(BgHex(C_BG_INPUT) + FgHex(C_FG_INPUT));

      if W.Value <> '' then
      begin
        if W.IsPassword then
          DispVal := StringOfChar('*', Length(W.Value))
        else
          DispVal := W.Value;
      end
      else
        DispVal := '';

      (* Pad / truncate to width *)
      if Length(DispVal) > WW then
        DispVal := Copy(DispVal, Length(DispVal) - WW + 1, WW);

      Write(DispVal);
      for I := Length(DispVal) + 1 to WW do Write(' ');

      (* Placeholder *)
      if (W.Value = '') then
      begin
        GotoXY(OffX + W.X, OffY + W.Y);
        Write(BgHex(C_BG_INPUT) + FgHex('#585b70'));
        PH := W.Placeholder;
        if Length(PH) > WW then PH := Copy(PH, 1, WW);
        Write(PH);
        for I := Length(PH) + 1 to WW do Write(' ');
      end;
      Write(ResetAttr);

      (* Label above *)
      if W.Text <> '' then
      begin
        GotoXY(OffX + W.X, OffY + W.Y - 1);
        Write(BgHex(C_BG_WIN) + FgHex(C_FG_LABEL) + W.Text + ResetAttr);
      end;
    end;

    wkButton:
    begin
      GotoXY(OffX + W.X, OffY + W.Y);
      if Focused then
        Write(BgHex(C_BG_BTNF) + FgHex(C_FG_BTN) + Bold)
      else
        Write(BgHex(C_BG_BTN)  + FgHex(C_FG_BTN));
      Write(' ' + W.Text + ' ');
      Write(ResetAttr);
    end;

    wkCheckbox:
    begin
      GotoXY(OffX + W.X, OffY + W.Y);
      Write(BgHex(C_BG_WIN) + FgHex(C_FG_LABEL));
      if W.Value = '1' then Write('[x] ') else Write('[ ] ');
      Write(W.Text + ResetAttr);
    end;
  end;
end;

(* Find the index of the nth interactive widget (Input/Button/Checkbox) *)
function FindInteractive(const Win: TKFrmWinDef; var FocusIdx: array of Integer): Integer;
var I, N: Integer;
begin
  N := 0;
  for I := 0 to Win.WCount - 1 do
    if Win.Widgets[I].Kind in [wkInput, wkButton, wkCheckbox] then
    begin
      if N < Length(FocusIdx) then
        FocusIdx[N] := I;
      Inc(N);
    end;
  Result := N;
end;

(* GKFrmCallback — set via KFrmSetCallback from ctminterpreter.lpr *)
var
  GKFrmCallback : TKFrmCallbackFn = nil;

procedure KFrmSetCallback(Fn: TKFrmCallbackFn);
begin
  GKFrmCallback := Fn;
end;

procedure KFrmShowWindow(WIdx: Integer);
var
  Win       : TKFrmWinDef;
  TW, TH    : Integer;
  WinW, WinH: Integer;
  OffX, OffY: Integer;
  FocusList : array[0..MAX_KFRM_WIDGETS - 1] of Integer;
  NFocus    : Integer;
  CurFocus  : Integer;
  I         : Integer;
  K         : TEditorKey;
  Done      : Boolean;
  FW        : ^TKFrmWidget;   (* pointer — used for mutation *)
  FW2       : TKFrmWidget;    (* value copy — used for reading *)

  procedure Redraw;
  var
    IsFocused : Boolean;
    FW        : TKFrmWidget;
    CurLen    : Integer;
    RI        : Integer;  (* local loop counter — avoids 4058 illegal counter *)
  begin
    HideCursor;
    DrawBorder(OffX, OffY, WinW, WinH + 1, Win.Title);
    for RI := 0 to Win.WCount - 1 do
    begin
      IsFocused := (NFocus > 0) and (FocusList[CurFocus] = RI);
      DrawWidget(Win.Widgets[RI], OffX, OffY + 1, IsFocused);
    end;
    (* Place cursor inside focused input *)
    if (NFocus > 0) and
       (Win.Widgets[FocusList[CurFocus]].Kind = wkInput) then
    begin
      FW := Win.Widgets[FocusList[CurFocus]];
      CurLen := Min(Length(FW.Value), FW.W);
      GotoXY(OffX + FW.X + CurLen, OffY + 1 + FW.Y);
      ShowCursor;
    end
    else
      ShowCursor;
  end;

begin
  if (WIdx < 0) or (WIdx >= GKFrmWinCount) then Exit;

  Win := GKFrmWindows[WIdx]; (* mutable local copy *)
  GKFrmActive := WIdx;

  GetTermSize(TW, TH);

  (* Compute window size from widget layout *)
  WinW := 50; WinH := 14;
  for I := 0 to Win.WCount - 1 do
  begin
    WinW := Max(WinW, Win.Widgets[I].X + Win.Widgets[I].W + 6);
    WinH := Max(WinH, Win.Widgets[I].Y + 3);
  end;
  WinW := Min(WinW, TW - 4);
  WinH := Min(WinH, TH - 6);

  OffX := Max(1, (TW - WinW) div 2);
  OffY := Max(1, (TH - WinH - 2) div 2);

  CurFocus := 0;
  FillChar(FocusList, SizeOf(FocusList), 0);  (* suppress hint 5057 *)
  NFocus   := FindInteractive(Win, FocusList);
  Done     := False;

  ClearScreen;
  Redraw;

  repeat
    K := ReadKey;
    case K.Kind of
      kkTab:
      begin
        if NFocus > 0 then
          CurFocus := (CurFocus + 1) mod NFocus;
      end;

      kkUp:
      begin
        if NFocus > 0 then
          CurFocus := (CurFocus - 1 + NFocus) mod NFocus;
      end;

      kkDown:
      begin
        if NFocus > 0 then
          CurFocus := (CurFocus + 1) mod NFocus;
      end;

      kkBackspace:
      begin
        if NFocus > 0 then
        begin
          FW := @Win.Widgets[FocusList[CurFocus]];
          if (FW^.Kind = wkInput) and (Length(FW^.Value) > 0) then
            Delete(FW^.Value, Length(FW^.Value), 1);
        end;
      end;

      kkEnter:
      begin
        if NFocus > 0 then
        begin
          FW2 := Win.Widgets[FocusList[CurFocus]];
          case FW2.Kind of
            wkButton:
            begin
              (* Copy mutated values back to global registry *)
              GKFrmWindows[WIdx] := Win;
              GKFrmActive := WIdx;
              TermDone;
              ClearScreen;
              ShowCursor;
              (* Fire the onClick CTM function *)
              if (FW2.OnClick <> '') and Assigned(GKFrmCallback) then
                GKFrmCallback(FW2.OnClick);
              TermInit;
              ClearScreen;
              HideCursor;
              (* Re-read window (setValue may have changed labels) *)
              Win := GKFrmWindows[WIdx];
            end;
            wkCheckbox:
            begin
              if Win.Widgets[FocusList[CurFocus]].Value = '1' then
                Win.Widgets[FocusList[CurFocus]].Value := '0'
              else
                Win.Widgets[FocusList[CurFocus]].Value := '1';
            end;
            wkInput:
            begin
              (* Tab to next *)
              CurFocus := (CurFocus + 1) mod NFocus;
            end;
          end;
        end;
      end;

      kkEscape: Done := True;

      kkCtrl:
        if UpCase(K.Ch) = 'Q' then Done := True;

      kkChar:
      begin
        if NFocus > 0 then
        begin
          FW := @Win.Widgets[FocusList[CurFocus]];
          if FW^.Kind = wkInput then
            FW^.Value := FW^.Value + K.Ch;
        end;
      end;
    end; (* case *)

    (* Sync mutated values to global so getValue works *)
    GKFrmWindows[WIdx] := Win;

    if not Done then Redraw;
  until Done;

  (* Final sync *)
  GKFrmWindows[WIdx] := Win;
  GKFrmActive := -1;

  ClearScreen;
  ShowCursor;
end;

(* ============================================================
  Method dispatch table
  ============================================================ *)

procedure RegisterMethod(const MethodName: string; Fn: TMethodFn);
begin
  if GMethodCount >= MAX_METHODS then
    raise Exception.Create('Method table overflow');
  GMethods[GMethodCount].MethodName := MethodName;
  GMethods[GMethodCount].Fn         := Fn;
  Inc(GMethodCount);
end;

function MethodFind(const MethodName: string): Integer;
var I: Integer;
begin
  for I := 0 to GMethodCount - 1 do
    if GMethods[I].MethodName = MethodName then Exit(I);
  Result := -1;
end;

function DispatchMethod(const Self_: TCTMValue; const MethodName: string;
                        const Args: array of TCTMValue): TCTMValue;
var Idx: Integer;
begin
  Idx := MethodFind(MethodName);
  if Idx >= 0 then
    Result := GMethods[Idx].Fn(Self_, Args)
  else
    raise Exception.Create('Unknown method: ' + MethodName);
end;

(* ============================================================
  Window method implementations
  ============================================================ *)

function Method_show(const Self_: TCTMValue;
                     const Args: array of TCTMValue): TCTMValue;
begin
  KFrmShowWindow(Self_.IVal);
  Result := CTMInt(0);
end;

function Method_hide(const Self_: TCTMValue;
                     const Args: array of TCTMValue): TCTMValue;
begin
  (* no-op in terminal mode *)
  Result := CTMInt(0);
end;

function Method_close(const Self_: TCTMValue;
                      const Args: array of TCTMValue): TCTMValue;
begin
  if GKFrmActive >= 0 then GKFrmActive := -1;
  Result := CTMInt(0);
end;

function Method_setTitle(const Self_: TCTMValue;
                         const Args: array of TCTMValue): TCTMValue;
begin
  if (Length(Args) >= 1) and (Self_.IVal >= 0) and
     (Self_.IVal < GKFrmWinCount) then
    GKFrmWindows[Self_.IVal].Title := Args[0].SVal;
  Result := CTMInt(0);
end;

(* ============================================================
  Built-in CTM functions registered by this plugin
  ============================================================ *)

function KBuiltin_createWindow(const Args: array of TCTMValue): TCTMValue;
var WinName: string; Idx: Integer;
begin
  if Length(Args) < 1 then begin Result := CTMInt(-1); Exit; end;
  WinName := Args[0].SVal;
  Idx := KFrmFindWindow(WinName);
  if Idx < 0 then
    raise Exception.Create('[kfrm] Unknown window: ' + WinName);
  Result := CTMInt(Idx);
end;

function KBuiltin_getValue(const Args: array of TCTMValue): TCTMValue;
begin
  if Length(Args) < 1 then begin Result := CTMStr(''); Exit; end;
  Result := CTMStr(KFrmGetValue(Args[0].SVal));
end;

function KBuiltin_setValue(const Args: array of TCTMValue): TCTMValue;
begin
  if Length(Args) >= 2 then
    KFrmSetValue(Args[0].SVal, Args[1].SVal);
  Result := CTMInt(0);
end;

function KBuiltin_closeWindow(const Args: array of TCTMValue): TCTMValue;
begin
  GKFrmActive := -1;
  Result := CTMInt(0);
end;

function KBuiltin_authenticate(const Args: array of TCTMValue): TCTMValue;
begin
  (* Stub — user overrides by defining an authenticate() function *)
  Result := CTMInt(0);
end;

function KBuiltin_showMainApp(const Args: array of TCTMValue): TCTMValue;
begin
  (* Stub — user overrides by defining showMainApp() *)
  WriteLn('[kfrm] showMainApp() — override this with your own function.');
  Result := CTMInt(0);
end;

(* ============================================================
  Initialization
  ============================================================ *)

procedure KFrmInitPlugin;
begin
  GKFrmWinCount := 0;
  GKFrmActive   := -1;
  GMethodCount  := 0;

  (* Register window methods *)
  RegisterMethod('show',     @Method_show);
  RegisterMethod('hide',     @Method_hide);
  RegisterMethod('close',    @Method_close);
  RegisterMethod('setTitle', @Method_setTitle);
end;

initialization
  KFrmInitPlugin;

end.
