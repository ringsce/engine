unit CTMPluginAPI;

{ ============================================================
  CTM Plugin API
  ------------------------------------------------------------
  Every embedded DSL plugin must:
    1. Add CTMPluginAPI to its uses clause.
    2. Inherit from TCTMPluginBase.
    3. Override  Name, Keywords, and Execute.
    4. Be registered with the global PluginManager at start-up.

  The interpreter passes an ICTMContext to Execute so plugins
  can read tokens, evaluate expressions, and access variables
  without depending on the interpreter internals directly.
  ============================================================ }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, Variants;

{ ---- Token types shared between interpreter and all plugins ---- }
type
  TTokenKind = (
    tkIdentifier,   // variable / function name
    tkNumber,       // integer literal
    tkFloat,        // floating-point literal
    tkString,       // "quoted string"
    tkOperator,     // + - * / = ; ( ) [ ] , .
    tkKeyword,      // registered language keyword
    tkEOF           // end of source
  );

  TToken = record
    Kind  : TTokenKind;
    Value : string;
  end;

{ ---- Variable value: integer, float, string, array, or error ---- }
  TCTMValue = record
    IsFloat  : Boolean;
    IsString : Boolean;
    IsArray  : Boolean;   { True = IVal holds an index into the array heap }
    IsError  : Boolean;   { True = value is a caught error (SVal = message) }
    IVal     : Int64;
    FVal     : Double;
    SVal     : string;
  end;

{ ---- Helpers to build TCTMValue ---- }
function CTMInt   (V: Int64):  TCTMValue;
function CTMFloat (V: Double): TCTMValue;
function CTMStr   (const V: string): TCTMValue;
function CTMArr   (HeapIdx: Integer): TCTMValue;   { array handle }
function CTMErr   (const Msg: string): TCTMValue;  { error value }
function CTMValueToStr(const V: TCTMValue): string;

{ ---- Exception raised by the throw keyword ---- }
type
  EThrownError = class(Exception)
  public
    ErrVal : string;   { the string value passed to throw }
    constructor Create(const Msg: string);
  end;

{ ---- Context interface: what a plugin can do with the interpreter ---- }
type
  ICTMContext = interface
    ['{A1B2C3D4-E5F6-7890-ABCD-EF1234567890}']

    { Current token (peek without consuming) }
    function  Current: TToken;

    { Advance to next token and return it }
    function  Advance: TToken;

    { Consume current token, raise if wrong kind }
    procedure Match(Kind: TTokenKind);

    { Full expression evaluator — handles numbers, vars, +, -, *, / }
    function  EvalExpr: TCTMValue;

    { Evaluate a single comma-separated argument list into an array }
    procedure EvalArgs(out Args: array of TCTMValue; Count: Integer);

    { Variable store }
    function  GetVar(const Name: string): TCTMValue;
    procedure SetVar(const Name: string; const Val: TCTMValue);
    function  VarExists(const Name: string): Boolean;

    { Output — writes a line to stdout }
    procedure Print(const S: string);

    { Raise a catchable error from plugin code }
    procedure Throw(const Msg: string);
  end;

{ ---- Base class every plugin inherits from ---- }
  TCTMPlugin = class
  public
    { Human-readable name shown in --plugins listing }
    function Name: string; virtual; abstract;

    { DSL namespace prefix (empty = global). e.g. 'math' → 'math.sqrt' }
    function Namespace: string; virtual;

    { List of keywords this plugin handles.
      If Namespace is non-empty, keywords are auto-prefixed:
        'sqrt' registers as 'math.sqrt' in the interpreter. }
    function Keywords: TStringArray; virtual; abstract;

    { Called when one of this plugin's keywords is the current token.
      Keyword is the matched keyword (without namespace prefix).
      Context provides full access to the token stream and symbol table. }
    procedure Execute(const Keyword: string;
                      Context: ICTMContext); virtual; abstract;

    { Called once when the plugin is loaded }
    procedure Initialize; virtual;

    { Called once when the interpreter exits }
    procedure Finalize; virtual;
  end;

  TCTMPluginClass = class of TCTMPlugin;

{ ---- Built-in function signature (used by the interpreter's builtin table) ---- }
type
  TBuiltinFn = function(const Args: array of TCTMValue): TCTMValue;

{ ---- C-callable built-in signature (used for natively loaded plugins) ----
  Functions exported by a .dll / .so / .dylib for use with the
  dllopen/dllcall/soopen/socall built-ins must use this signature
  and be declared with "cdecl" + "export".

  "cdecl" routines cannot take "array of T" parameters (no hidden
  high/length is passed), so arguments are passed as a plain
  pointer + count instead — a real C ABI. }
type
  PCTMValue  = ^TCTMValue;
  TBuiltinFnC = function(Args: PCTMValue; ArgCount: LongInt): TCTMValue; cdecl;

implementation

{ ---- EThrownError ---- }

constructor EThrownError.Create(const Msg: string);
begin
  inherited Create(Msg);
  ErrVal := Msg;
end;

{ ---- TCTMValue helpers ---- }

function CTMInt(V: Int64): TCTMValue;
begin
  Result.IsFloat  := False;
  Result.IsString := False;
  Result.IsArray  := False;
  Result.IsError  := False;
  Result.IVal     := V;
  Result.FVal     := V;
  Result.SVal     := IntToStr(V);
end;

function CTMFloat(V: Double): TCTMValue;
begin
  Result.IsFloat  := True;
  Result.IsString := False;
  Result.IsArray  := False;
  Result.IsError  := False;
  Result.IVal     := Round(V);
  Result.FVal     := V;
  Result.SVal     := FloatToStr(V);
end;

function CTMStr(const V: string): TCTMValue;
begin
  Result.IsFloat  := False;
  Result.IsString := True;
  Result.IsArray  := False;
  Result.IsError  := False;
  Result.IVal     := 0;
  Result.FVal     := 0;
  Result.SVal     := V;
end;

function CTMArr(HeapIdx: Integer): TCTMValue;
begin
  Result.IsFloat  := False;
  Result.IsString := False;
  Result.IsArray  := True;
  Result.IsError  := False;
  Result.IVal     := HeapIdx;
  Result.FVal     := HeapIdx;
  Result.SVal     := '[array]';
end;

function CTMErr(const Msg: string): TCTMValue;
begin
  Result.IsFloat  := False;
  Result.IsString := False;
  Result.IsArray  := False;
  Result.IsError  := True;
  Result.IVal     := 0;
  Result.FVal     := 0;
  Result.SVal     := Msg;
end;

function CTMValueToStr(const V: TCTMValue): string;
begin
  if V.IsString then
    Result := V.SVal
  else if V.IsFloat then
    Result := FloatToStr(V.FVal)
  else
    Result := IntToStr(V.IVal);
end;

{ ---- TCTMPlugin defaults ---- }

function TCTMPlugin.Namespace: string;
begin
  Result := '';
end;

procedure TCTMPlugin.Initialize;
begin
  { override to set up resources }
end;

procedure TCTMPlugin.Finalize;
begin
  { override to release resources }
end;

end.
