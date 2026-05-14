unit KFrmSynHighlighter;

(* ============================================================
  KFrmSynHighlighter — SynEdit syntax highlighter for .kfrm files
  ------------------------------------------------------------
  Drop into your Lazarus project and attach to any TSynEdit:

    var HL := TKFrmSynHighlighter.Create(Self);
    SynEdit1.Highlighter := HL;

  Token categories
  ----------------
  tkWindowKW    Window                          (keyword)
  tkWidgetKW    Label  Input  Button  Checkbox  (widget type)
  tkProperty    title  text  x  y  width  …    (property name)
  tkColon       :                               (separator)
  tkString      "quoted strings"
  tkNumber      integer literals
  tkBrace       {  }
  tkColor       red  green  cyan  yellow  …     (named colours)
  tkIdent       all other identifiers
  tkComment     # …  and  // …  (line comments)
  tkSpace       whitespace

  Colour palette (Monokai dark, matches kfrmplugin TUI colours)
  --------------------------------------------------------------
  Window kw   #f92672  pink/red   bold
  Widget kw   #fd971f  orange     bold
  Property    #66d9ef  cyan
  Colon       #a6e22e  green
  String      #e6db74  yellow
  Number      #ae81ff  purple
  Brace       #66d9ef  cyan       bold
  Color value coloured with their own colour
  Identifiers #f8f8f2  white
  Comments    #75715e  grey       italic
  ============================================================ *)

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, Graphics, SynEditHighlighter;

type
  TtkTokenKind = (
    tkUnknown,
    tkWindowKW,    (* Window *)
    tkWidgetKW,    (* Label Input Button Checkbox *)
    tkProperty,    (* title text x y width … *)
    tkColon,       (* : *)
    tkString,      (* "…" *)
    tkNumber,      (* 42 *)
    tkBrace,       (* { } *)
    tkColor,       (* red green cyan yellow blue white black *)
    tkIdent,       (* everything else *)
    tkComment,     (* # … or // … *)
    tkSpace
  );

  TKFrmSynHighlighter = class(TSynCustomHighlighter)
  private
    FLine    : string;
    FLineLen : Integer;
    FRun     : Integer;
    FTokenPos: Integer;
    FTokenKind: TtkTokenKind;

    (* Attributes *)
    FWindowKWAttri : TSynHighlighterAttributes;
    FWidgetKWAttri : TSynHighlighterAttributes;
    FPropertyAttri : TSynHighlighterAttributes;
    FColonAttri    : TSynHighlighterAttributes;
    FStringAttri   : TSynHighlighterAttributes;
    FNumberAttri   : TSynHighlighterAttributes;
    FBraceAttri    : TSynHighlighterAttributes;
    FColorAttri    : TSynHighlighterAttributes;
    FIdentAttri    : TSynHighlighterAttributes;
    FCommentAttri  : TSynHighlighterAttributes;
    FSpaceAttri    : TSynHighlighterAttributes;

    (* Scanner procedures *)
    procedure CommentProc;
    procedure StringProc;
    procedure NumberProc;
    procedure BraceProc;
    procedure ColonProc;
    procedure IdentProc;
    procedure SpaceProc;
    procedure UnknownProc;

    (* Keyword classifiers *)
    function IsWindowKW  (const S: string): Boolean;
    function IsWidgetKW  (const S: string): Boolean;
    function IsProperty  (const S: string): Boolean;
    function IsColorValue(const S: string): Boolean;
    function ColorForValue(const S: string): TColor;

  protected
    function GetSampleSource: string; override;

  public
    constructor Create(AOwner: TComponent); override;

    class function GetLanguageName: string; override;
    function  GetDefaultAttribute(Index: Integer): TSynHighlighterAttributes; override;
    function  GetEol: Boolean; override;
    function  GetToken: string; override;
    function  GetTokenAttribute: TSynHighlighterAttributes; override;
    function  GetTokenKind: Integer; override;
    function  GetTokenPos: Integer; override;
    procedure Next; override;
    procedure SetLine(const NewValue: string; LineNumber: Integer); override;

    property WindowKWAttri : TSynHighlighterAttributes read FWindowKWAttri;
    property WidgetKWAttri : TSynHighlighterAttributes read FWidgetKWAttri;
    property PropertyAttri : TSynHighlighterAttributes read FPropertyAttri;
    property ColonAttri    : TSynHighlighterAttributes read FColonAttri;
    property StringAttri   : TSynHighlighterAttributes read FStringAttri;
    property NumberAttri   : TSynHighlighterAttributes read FNumberAttri;
    property BraceAttri    : TSynHighlighterAttributes read FBraceAttri;
    property ColorAttri    : TSynHighlighterAttributes read FColorAttri;
    property IdentAttri    : TSynHighlighterAttributes read FIdentAttri;
    property CommentAttri  : TSynHighlighterAttributes read FCommentAttri;
    property SpaceAttri    : TSynHighlighterAttributes read FSpaceAttri;
  end;

implementation

(* ============================================================
  Keyword tables
  ============================================================ *)

const
  KFrmWindowKW: array[0..0] of string = (
    'window'
  );

  KFrmWidgetKW: array[0..4] of string = (
    'label', 'input', 'button', 'checkbox', 'dropdown'
  );

  KFrmProperties: array[0..15] of string = (
    'title', 'text', 'value', 'placeholder',
    'x', 'y', 'width', 'w', 'height', 'h',
    'type', 'color', 'colour', 'onclick',
    'checked', 'disabled'
  );

  KFrmColors: array[0..9] of string = (
    'red', 'green', 'cyan', 'yellow', 'blue',
    'white', 'black', 'orange', 'purple', 'magenta'
  );

(* ============================================================
  Colour helper
  ============================================================ *)

function HexToColor(const Hex: string): TColor;
var R, G, B: Byte;
begin
  R := StrToInt('$' + Copy(Hex, 2, 2));
  G := StrToInt('$' + Copy(Hex, 4, 2));
  B := StrToInt('$' + Copy(Hex, 6, 2));
  Result := TColor((B shl 16) or (G shl 8) or R);
end;

(* ============================================================
  Constructor
  ============================================================ *)

constructor TKFrmSynHighlighter.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  (* Window keyword — pink/red bold *)
  FWindowKWAttri := TSynHighlighterAttributes.Create('Window', 'Window');
  FWindowKWAttri.Foreground := HexToColor('#f92672');
  FWindowKWAttri.Style      := [fsBold];
  AddAttribute(FWindowKWAttri);

  (* Widget keywords — orange bold *)
  FWidgetKWAttri := TSynHighlighterAttributes.Create('Widget', 'Widget');
  FWidgetKWAttri.Foreground := HexToColor('#fd971f');
  FWidgetKWAttri.Style      := [fsBold];
  AddAttribute(FWidgetKWAttri);

  (* Property names — cyan *)
  FPropertyAttri := TSynHighlighterAttributes.Create('Property', 'Property');
  FPropertyAttri.Foreground := HexToColor('#66d9ef');
  AddAttribute(FPropertyAttri);

  (* Colon — green *)
  FColonAttri := TSynHighlighterAttributes.Create('Colon', 'Colon');
  FColonAttri.Foreground := HexToColor('#a6e22e');
  AddAttribute(FColonAttri);

  (* Strings — yellow *)
  FStringAttri := TSynHighlighterAttributes.Create('String', 'String');
  FStringAttri.Foreground := HexToColor('#e6db74');
  AddAttribute(FStringAttri);

  (* Numbers — purple *)
  FNumberAttri := TSynHighlighterAttributes.Create('Number', 'Number');
  FNumberAttri.Foreground := HexToColor('#ae81ff');
  AddAttribute(FNumberAttri);

  (* Braces — cyan bold *)
  FBraceAttri := TSynHighlighterAttributes.Create('Brace', 'Brace');
  FBraceAttri.Foreground := HexToColor('#66d9ef');
  FBraceAttri.Style      := [fsBold];
  AddAttribute(FBraceAttri);

  (* Named colour values — displayed in their own colour *)
  FColorAttri := TSynHighlighterAttributes.Create('Color Value', 'Color Value');
  FColorAttri.Foreground := HexToColor('#a6e22e');
  FColorAttri.Style      := [fsBold];
  AddAttribute(FColorAttri);

  (* Identifiers — white *)
  FIdentAttri := TSynHighlighterAttributes.Create('Identifier', 'Identifier');
  FIdentAttri.Foreground := HexToColor('#f8f8f2');
  AddAttribute(FIdentAttri);

  (* Comments — grey italic *)
  FCommentAttri := TSynHighlighterAttributes.Create('Comment', 'Comment');
  FCommentAttri.Foreground := HexToColor('#75715e');
  FCommentAttri.Style      := [fsItalic];
  AddAttribute(FCommentAttri);

  (* Space *)
  FSpaceAttri := TSynHighlighterAttributes.Create('Space', 'Space');
  AddAttribute(FSpaceAttri);

  SetHighLightChange(nil);
end;

(* ============================================================
  Keyword lookup
  ============================================================ *)

function TKFrmSynHighlighter.IsWindowKW(const S: string): Boolean;
var I: Integer;
begin
  for I := Low(KFrmWindowKW) to High(KFrmWindowKW) do
    if KFrmWindowKW[I] = LowerCase(S) then Exit(True);
  Result := False;
end;

function TKFrmSynHighlighter.IsWidgetKW(const S: string): Boolean;
var I: Integer;
begin
  for I := Low(KFrmWidgetKW) to High(KFrmWidgetKW) do
    if KFrmWidgetKW[I] = LowerCase(S) then Exit(True);
  Result := False;
end;

function TKFrmSynHighlighter.IsProperty(const S: string): Boolean;
var I: Integer;
begin
  for I := Low(KFrmProperties) to High(KFrmProperties) do
    if KFrmProperties[I] = LowerCase(S) then Exit(True);
  Result := False;
end;

function TKFrmSynHighlighter.IsColorValue(const S: string): Boolean;
var I: Integer;
begin
  for I := Low(KFrmColors) to High(KFrmColors) do
    if KFrmColors[I] = LowerCase(S) then Exit(True);
  Result := False;
end;

function TKFrmSynHighlighter.ColorForValue(const S: string): TColor;
var L: string;
begin
  L := LowerCase(S);
  if L = 'red'     then Result := HexToColor('#f38ba8')
  else if L = 'green'   then Result := HexToColor('#a6e3a1')
  else if L = 'cyan'    then Result := HexToColor('#89dceb')
  else if L = 'yellow'  then Result := HexToColor('#f9e2af')
  else if L = 'blue'    then Result := HexToColor('#89b4fa')
  else if L = 'white'   then Result := HexToColor('#cdd6f4')
  else if L = 'black'   then Result := HexToColor('#1e1e2e')
  else if L = 'orange'  then Result := HexToColor('#fab387')
  else if L = 'purple'  then Result := HexToColor('#cba6f7')
  else if L = 'magenta' then Result := HexToColor('#f5c2e7')
  else                       Result := HexToColor('#a6e22e');
end;

(* ============================================================
  Scanner procedures
  ============================================================ *)

procedure TKFrmSynHighlighter.SpaceProc;
begin
  FTokenKind := tkSpace;
  while (FRun <= FLineLen) and (FLine[FRun] in [' ', #9]) do
    Inc(FRun);
end;

procedure TKFrmSynHighlighter.CommentProc;
begin
  FTokenKind := tkComment;
  (* Consume to end of line — handles both # and // *)
  while FRun <= FLineLen do Inc(FRun);
end;

procedure TKFrmSynHighlighter.StringProc;
begin
  FTokenKind := tkString;
  Inc(FRun); (* opening " *)
  while FRun <= FLineLen do
  begin
    if FLine[FRun] = '\' then
    begin
      Inc(FRun);
      if FRun <= FLineLen then Inc(FRun);
    end
    else if FLine[FRun] = '"' then
    begin
      Inc(FRun); (* closing " *)
      Break;
    end
    else
      Inc(FRun);
  end;
end;

procedure TKFrmSynHighlighter.NumberProc;
begin
  FTokenKind := tkNumber;
  while (FRun <= FLineLen) and (FLine[FRun] in ['0'..'9']) do
    Inc(FRun);
end;

procedure TKFrmSynHighlighter.BraceProc;
begin
  FTokenKind := tkBrace;
  Inc(FRun);
end;

procedure TKFrmSynHighlighter.ColonProc;
begin
  FTokenKind := tkColon;
  Inc(FRun);
end;

procedure TKFrmSynHighlighter.IdentProc;
var
  Start: Integer;
  Word : string;
begin
  Start := FRun;
  while (FRun <= FLineLen) and
        (FLine[FRun] in ['A'..'Z', 'a'..'z', '0'..'9', '_']) do
    Inc(FRun);

  Word := Copy(FLine, Start, FRun - Start);

  if IsWindowKW(Word) then
    FTokenKind := tkWindowKW
  else if IsWidgetKW(Word) then
    FTokenKind := tkWidgetKW
  else if IsProperty(Word) then
    FTokenKind := tkProperty
  else if IsColorValue(Word) then
  begin
    FTokenKind := tkColor;
    (* Update the colour attribute dynamically to show the colour itself *)
    FColorAttri.Foreground := ColorForValue(Word);
  end
  else
    FTokenKind := tkIdent;
end;

procedure TKFrmSynHighlighter.UnknownProc;
begin
  FTokenKind := tkUnknown;
  Inc(FRun);
end;

(* ============================================================
  Core SynEdit interface
  ============================================================ *)

procedure TKFrmSynHighlighter.SetLine(const NewValue: string;
                                      LineNumber: Integer);
begin
  inherited SetLine(NewValue, LineNumber);
  FLine    := NewValue;
  FLineLen := Length(FLine);
  FRun     := 1;
  Next;
end;

procedure TKFrmSynHighlighter.Next;
begin
  FTokenPos := FRun;

  if FRun > FLineLen then
  begin
    FTokenKind := tkUnknown;
    Exit;
  end;

  case FLine[FRun] of
    '#':
      CommentProc;

    '/':
    begin
      if (FRun < FLineLen) and (FLine[FRun + 1] = '/') then
        CommentProc
      else
        UnknownProc;
    end;

    '"':
      StringProc;

    '0'..'9':
      NumberProc;

    '{', '}':
      BraceProc;

    ':':
      ColonProc;

    ' ', #9:
      SpaceProc;

    'A'..'Z', 'a'..'z', '_':
      IdentProc;

    else
      UnknownProc;
  end;
end;

function TKFrmSynHighlighter.GetEol: Boolean;
begin
  Result := (FTokenKind = tkUnknown) and (FRun > FLineLen);
end;

function TKFrmSynHighlighter.GetToken: string;
begin
  Result := Copy(FLine, FTokenPos, FRun - FTokenPos);
end;

function TKFrmSynHighlighter.GetTokenPos: Integer;
begin
  Result := FTokenPos - 1;  (* SynEdit expects 0-based *)
end;

function TKFrmSynHighlighter.GetTokenKind: Integer;
begin
  Result := Ord(FTokenKind);
end;

function TKFrmSynHighlighter.GetTokenAttribute: TSynHighlighterAttributes;
begin
  case FTokenKind of
    tkWindowKW  : Result := FWindowKWAttri;
    tkWidgetKW  : Result := FWidgetKWAttri;
    tkProperty  : Result := FPropertyAttri;
    tkColon     : Result := FColonAttri;
    tkString    : Result := FStringAttri;
    tkNumber    : Result := FNumberAttri;
    tkBrace     : Result := FBraceAttri;
    tkColor     : Result := FColorAttri;
    tkIdent     : Result := FIdentAttri;
    tkComment   : Result := FCommentAttri;
    tkSpace     : Result := FSpaceAttri;
    else          Result := nil;
  end;
end;

function TKFrmSynHighlighter.GetDefaultAttribute(Index: Integer): TSynHighlighterAttributes;
begin
  case Index of
    SYN_ATTR_COMMENT   : Result := FCommentAttri;
    SYN_ATTR_IDENTIFIER: Result := FIdentAttri;
    SYN_ATTR_KEYWORD   : Result := FWindowKWAttri;
    SYN_ATTR_STRING    : Result := FStringAttri;
    SYN_ATTR_WHITESPACE: Result := FSpaceAttri;
    else                 Result := nil;
  end;
end;

class function TKFrmSynHighlighter.GetLanguageName: string;
begin
  Result := 'KFrm';
end;

function TKFrmSynHighlighter.GetSampleSource: string;
begin
  Result :=
    '// Login form definition'                    + LineEnding +
    'Window LoginWindow {'                         + LineEnding +
    '    title: "Login — CTM App"'                + LineEnding +
    ''                                             + LineEnding +
    '    Label titleLabel {'                       + LineEnding +
    '        text:  "Please sign in"'              + LineEnding +
    '        x: 4   y: 1'                          + LineEnding +
    '        color: cyan'                          + LineEnding +
    '    }'                                        + LineEnding +
    ''                                             + LineEnding +
    '    Input usernameInput {'                    + LineEnding +
    '        text:        "Username"'              + LineEnding +
    '        placeholder: "Enter username"'        + LineEnding +
    '        x: 4   y: 4   width: 28'             + LineEnding +
    '    }'                                        + LineEnding +
    ''                                             + LineEnding +
    '    Input passwordInput {'                    + LineEnding +
    '        type:        password'                + LineEnding +
    '        placeholder: "Enter password"'        + LineEnding +
    '        x: 4   y: 7   width: 28'             + LineEnding +
    '    }'                                        + LineEnding +
    ''                                             + LineEnding +
    '    Button loginButton {'                     + LineEnding +
    '        text:    " Login "'                   + LineEnding +
    '        x: 4   y: 10'                         + LineEnding +
    '        onClick: handleLogin'                  + LineEnding +
    '    }'                                        + LineEnding +
    ''                                             + LineEnding +
    '    Label messageLabel {'                     + LineEnding +
    '        text:  ""'                            + LineEnding +
    '        x: 4   y: 12'                         + LineEnding +
    '        color: red'                           + LineEnding +
    '    }'                                        + LineEnding +
    '}';
end;

end.
