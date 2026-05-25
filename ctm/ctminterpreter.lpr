program CTMInterpreter;

(* ============================================================
  CTM Interpreter — Plugin-aware edition
  ------------------------------------------------------------
  Architecture
  ~~~~~~~~~~~~
  ctmpluginapi.pas   — shared types + ICTMContext + TCTMPlugin
  pluginmanager.pas  — singleton registry + keyword dispatch
  mathplugin.pas     — math.*   DSL
  stringplugin.pas   — str.*    DSL
  fileplugin.pas     — file.*   DSL
  netplugin.pas      — net.*    DSL
  sysplugin.pas      — sys.*    DSL
  ctminterpreter.lpr — lexer, parser, context impl, main

  How plugins hook in
  ~~~~~~~~~~~~~~~~~~~
  Each plugin unit adds itself to PluginMgr in its
  initialization section (bottom of each plugin file).
  When the parser hits a keyword it doesn't own, it calls
    PluginMgr.FindPlugin(token)
  and delegates Execute to the plugin that claims it.

  The TInterpreterContext object implements ICTMContext
  so plugins can drive the lexer and symbol table without
  tight coupling to this file.
  ============================================================ *)

(*$mode objfpc*)(*$H+*)

uses
  SysUtils, Classes, Math, StrUtils, Variants, Process,
  fphttpclient, opensslsockets,
  (* Plugin infrastructure *)
  CTMPluginAPI, PluginManager,
  (* Built-in plugins — add new units here to register them *)
  MathPlugin, StringPlugin, FilePlugin, NetPlugin, sysPlugin,
  (* UI form system *)
  KFrmPlugin,
  (* CLI editor — opened with  ctminterpreter :edit [file] *)
  TermUtils, EditorHL, CTMEditorUnit, dslSafety;

(* ============================================================
  Lexer state (file-global so ICTMContext can reach it)
  ============================================================ *)
const
  PLUGINS_REPO_URL = 'https://github.com/ringsce/plugins.git';
  PLUGINS_DIR      = 'plugins';

  NativeKeywords: array[0..19] of string = (
    'let', 'print', 'pull', 'update', 'if', 'end',
    'function', 'return', 'var',
    'for', 'foreach', 'in', 'while',
    'break', 'continue',
    'try', 'catch', 'finally', 'throw',
    'import'
  );

var
  GSource  : string;
  GPos     : Integer;
  GCurrent : TToken;

(* ============================================================
  Symbol table
  ============================================================ *)
const
  MAX_SYMBOLS = 512;

type
  TSymbolEntry = record
    Name : string;
    Val  : TCTMValue;
  end;

var
  GSymbols : array[0..MAX_SYMBOLS - 1] of TSymbolEntry;
  GSymCount: Integer = 0;

function SymFind(const Name: string): Integer;
var
  I: Integer;
begin
  for I := 0 to GSymCount - 1 do
    if GSymbols[I].Name = Name then
      Exit(I);
  Result := -1;
end;

procedure SymSet(const Name: string; const V: TCTMValue);
var
  I: Integer;
begin
  I := SymFind(Name);
  if I >= 0 then
    GSymbols[I].Val := V
  else
  begin
    if GSymCount >= MAX_SYMBOLS then
      raise Exception.Create('Symbol table overflow');
    GSymbols[GSymCount].Name := Name;
    GSymbols[GSymCount].Val  := V;
    Inc(GSymCount);
  end;
end;

function SymGet(const Name: string): TCTMValue;
var
  I: Integer;
begin
  I := SymFind(Name);
  if I >= 0 then
    Result := GSymbols[I].Val
  else
    raise Exception.Create('Undefined variable: ' + Name);
end;

(* ============================================================
  Function table
  ============================================================ *)
const
  MAX_FUNCS  = 128;
  MAX_PARAMS = 16;

type
  TFuncEntry = record
    FuncName   : string;
    ParamCount : Integer;
    Params     : array[0..MAX_PARAMS - 1] of string;
    Body       : string;   (* raw source text of the function body *)
  end;

var
  GFuncs    : array[0..MAX_FUNCS - 1] of TFuncEntry;
  GFuncCount: Integer = 0;

function FuncFind(const FName: string): Integer;
var I: Integer;
begin
  for I := 0 to GFuncCount - 1 do
    if GFuncs[I].FuncName = FName then Exit(I);
  Result := -1;
end;

(* ============================================================
  Return signal — raised by 'return', caught by CallFunction
  ============================================================ *)
type
  EReturnSignal = class(Exception)
  public
    RetVal: TCTMValue;
    constructor Create(const V: TCTMValue);
  end;

constructor EReturnSignal.Create(const V: TCTMValue);
begin
  inherited Create('__return__');
  RetVal := V;
end;

(* ============================================================
  Break / Continue signals for loops
  ============================================================ *)
type
  EBreakSignal    = class(Exception);
  EContinueSignal = class(Exception);

(* ============================================================
  Array heap
  Kayte arrays are dynamic; each array is stored as a
  TStringList of serialised TCTMValue items (IVal or SVal).
  GCurrent array value carries an index into GArrayHeap.
  The IsArray flag on TCTMValue distinguishes array handles.
  ============================================================ *)
const
  MAX_ARRAYS = 256;

type
  TCTMArray = class
    Items: array of TCTMValue;
    function  Len: Integer;
    procedure Push(const V: TCTMValue);
  end;

function  TCTMArray.Len: Integer;
begin Result := Length(Items); end;

procedure TCTMArray.Push(const V: TCTMValue);
begin
  SetLength(Items, Length(Items) + 1);
  Items[High(Items)] := V;
end;

var
  GArrayHeap : array[0..MAX_ARRAYS - 1] of TCTMArray;
  GArrayCount: Integer = 0;

function NewArray: Integer;
begin
  if GArrayCount >= MAX_ARRAYS then
    raise Exception.Create('Array heap overflow');
  GArrayHeap[GArrayCount] := TCTMArray.Create;
  Result := GArrayCount;
  Inc(GArrayCount);
end;

(* ============================================================
  Built-in function table
  — callable as  name(arg1, arg2, ...)  from any expression
  — checked BEFORE user-defined functions in InterpPrimary
  ============================================================ *)
const
  MAX_BUILTINS = 64;

type
  TBuiltinEntry = record
    FuncName : string;
    Fn       : TBuiltinFn;
  end;

var
  GBuiltins     : array[0..MAX_BUILTINS - 1] of TBuiltinEntry;
  GBuiltinCount : Integer = 0;

procedure RegisterBuiltin(const FuncName: string; Fn: TBuiltinFn);
begin
  if GBuiltinCount >= MAX_BUILTINS then
    raise Exception.Create('Built-in table overflow');
  GBuiltins[GBuiltinCount].FuncName := FuncName;
  GBuiltins[GBuiltinCount].Fn       := Fn;
  Inc(GBuiltinCount);
end;

function BuiltinFind(const FuncName: string): Integer;
var I: Integer;
begin
  for I := 0 to GBuiltinCount - 1 do
    if GBuiltins[I].FuncName = FuncName then Exit(I);
  Result := -1;
end;

function CallBuiltin(Idx: Integer; const Args: array of TCTMValue): TCTMValue;
begin
  Result := GBuiltins[Idx].Fn(Args);
end;

(* ---- Helper to get a string arg safely ---- *)
function BArg(const Args: array of TCTMValue; I: Integer): TCTMValue;
begin
  if I < Length(Args) then Result := Args[I]
  else Result := CTMStr('');
end;

(* ============================================================
  Built-in function implementations
  ============================================================ *)

(* --- len(value) --- *)
function Builtin_len(const Args: array of TCTMValue): TCTMValue;
var V: TCTMValue;
begin
  if Length(Args) < 1 then begin Result := CTMInt(0); Exit; end;
  V := Args[0];
  if V.IsArray then
    Result := CTMInt(GArrayHeap[V.IVal].Len)
  else
    Result := CTMInt(Length(V.SVal));
end;

(* --- toUpper(str) --- *)
function Builtin_toUpper(const Args: array of TCTMValue): TCTMValue;
begin
  if Length(Args) < 1 then begin Result := CTMStr(''); Exit; end;
  Result := CTMStr(UpperCase(Args[0].SVal));
end;

(* --- toLower(str) --- *)
function Builtin_toLower(const Args: array of TCTMValue): TCTMValue;
begin
  if Length(Args) < 1 then begin Result := CTMStr(''); Exit; end;
  Result := CTMStr(LowerCase(Args[0].SVal));
end;

(* --- trim(str) --- *)
function Builtin_trim(const Args: array of TCTMValue): TCTMValue;
begin
  if Length(Args) < 1 then begin Result := CTMStr(''); Exit; end;
  Result := CTMStr(Trim(Args[0].SVal));
end;

(* --- substr(str, start[, length]) --- 0-based start *)
function Builtin_substr(const Args: array of TCTMValue): TCTMValue;
var S: string; Start, Len_: Integer;
begin
  if Length(Args) < 2 then begin Result := CTMStr(''); Exit; end;
  S := Args[0].SVal;
  Start := Args[1].IVal + 1;  (* convert 0-based to 1-based *)
  if Length(Args) >= 3 then Len_ := Args[2].IVal
  else Len_ := Length(S);
  Result := CTMStr(Copy(S, Start, Len_));
end;

(* --- charAt(str, index) --- 0-based *)
function Builtin_charAt(const Args: array of TCTMValue): TCTMValue;
var S: string; I: Integer;
begin
  if Length(Args) < 2 then begin Result := CTMStr(''); Exit; end;
  S := Args[0].SVal;
  I := Args[1].IVal + 1;
  if (I >= 1) and (I <= Length(S)) then Result := CTMStr(S[I])
  else Result := CTMStr('');
end;

(* --- indexOf(str, needle) --- returns 0-based index or -1 *)
function Builtin_indexOf(const Args: array of TCTMValue): TCTMValue;
var P: Integer;
begin
  if Length(Args) < 2 then begin Result := CTMInt(-1); Exit; end;
  P := Pos(Args[1].SVal, Args[0].SVal);
  if P > 0 then Result := CTMInt(P - 1)
  else Result := CTMInt(-1);
end;

(* --- replace(str, old, new) --- *)
function Builtin_replace(const Args: array of TCTMValue): TCTMValue;
begin
  if Length(Args) < 3 then begin Result := CTMStr(''); Exit; end;
  Result := CTMStr(StringReplace(Args[0].SVal, Args[1].SVal,
                                 Args[2].SVal, [rfReplaceAll]));
end;

(* --- split(str, delimiter) --- returns array *)
function Builtin_split(const Args: array of TCTMValue): TCTMValue;
var
  S, Delim, Part: string;
  AIdx, P, DLen : Integer;
begin
  if Length(Args) < 1 then begin Result := CTMArr(NewArray); Exit; end;
  S     := Args[0].SVal;
  Delim := IfThen(Length(Args) >= 2, Args[1].SVal, ',');
  AIdx  := NewArray;
  DLen  := Length(Delim);
  if DLen = 0 then
  begin
    (* split into individual characters *)
    for P := 1 to Length(S) do
      GArrayHeap[AIdx].Push(CTMStr(S[P]));
  end
  else
  begin
    while True do
    begin
      P := Pos(Delim, S);
      if P = 0 then begin GArrayHeap[AIdx].Push(CTMStr(S)); Break; end;
      Part := Copy(S, 1, P - 1);
      GArrayHeap[AIdx].Push(CTMStr(Part));
      Delete(S, 1, P + DLen - 1);
    end;
  end;
  Result := CTMArr(AIdx);
end;

(* --- join(array, separator) --- *)
function Builtin_join(const Args: array of TCTMValue): TCTMValue;
var
  Arr : TCTMArray;
  Sep : string;
  Out : string;
  I   : Integer;
begin
  if (Length(Args) < 1) or not Args[0].IsArray then
  begin Result := CTMStr(''); Exit; end;
  Arr := GArrayHeap[Args[0].IVal];
  Sep := IfThen(Length(Args) >= 2, Args[1].SVal, '');
  Out := '';
  for I := 0 to Arr.Len - 1 do
  begin
    if I > 0 then Out := Out + Sep;
    Out := Out + CTMValueToStr(Arr.Items[I]);
  end;
  Result := CTMStr(Out);
end;

(* --- push(array, value) --- mutates array, returns new length *)
function Builtin_push(const Args: array of TCTMValue): TCTMValue;
begin
  if (Length(Args) < 2) or not Args[0].IsArray then
  begin Result := CTMInt(0); Exit; end;
  GArrayHeap[Args[0].IVal].Push(Args[1]);
  Result := CTMInt(GArrayHeap[Args[0].IVal].Len);
end;

(* --- pop(array) --- removes and returns last element *)
function Builtin_pop(const Args: array of TCTMValue): TCTMValue;
var Arr: TCTMArray; L: Integer;
begin
  if (Length(Args) < 1) or not Args[0].IsArray then
  begin Result := CTMStr(''); Exit; end;
  Arr := GArrayHeap[Args[0].IVal];
  L   := Arr.Len;
  if L = 0 then begin Result := CTMStr(''); Exit; end;
  Result := Arr.Items[L - 1];
  SetLength(Arr.Items, L - 1);
end;

(* --- slice(array, start[, end]) --- returns new sub-array, 0-based *)
function Builtin_slice(const Args: array of TCTMValue): TCTMValue;
var
  Src   : TCTMArray;
  AIdx  : Integer;
  Start_, End_: Integer;
  I     : Integer;
begin
  if (Length(Args) < 2) or not Args[0].IsArray then
  begin Result := CTMArr(NewArray); Exit; end;
  Src    := GArrayHeap[Args[0].IVal];
  Start_ := Args[1].IVal;
  if Length(Args) >= 3 then End_ := Args[2].IVal
  else End_ := Src.Len;
  AIdx := NewArray;
  for I := Start_ to End_ - 1 do
    if (I >= 0) and (I < Src.Len) then
      GArrayHeap[AIdx].Push(Src.Items[I]);
  Result := CTMArr(AIdx);
end;

(* --- parseInt(str) --- *)
function Builtin_parseInt(const Args: array of TCTMValue): TCTMValue;
var N: Int64;
begin
  if Length(Args) < 1 then begin Result := CTMInt(0); Exit; end;
  if TryStrToInt64(Args[0].SVal, N) then Result := CTMInt(N)
  else Result := CTMInt(0);
end;

(* --- parseFloat(str) --- *)
function Builtin_parseFloat(const Args: array of TCTMValue): TCTMValue;
var F: Double;
begin
  if Length(Args) < 1 then begin Result := CTMFloat(0); Exit; end;
  if TryStrToFloat(Args[0].SVal, F) then Result := CTMFloat(F)
  else Result := CTMFloat(0);
end;

(* --- toString(value) --- *)
function Builtin_toString(const Args: array of TCTMValue): TCTMValue;
begin
  if Length(Args) < 1 then begin Result := CTMStr(''); Exit; end;
  Result := CTMStr(CTMValueToStr(Args[0]));
end;

(* --- typeName(value) --- *)
function Builtin_typeName(const Args: array of TCTMValue): TCTMValue;
var V: TCTMValue;
begin
  if Length(Args) < 1 then begin Result := CTMStr('void'); Exit; end;
  V := Args[0];
  if V.IsArray  then Result := CTMStr('array')
  else if V.IsError  then Result := CTMStr('error')
  else if V.IsString then Result := CTMStr('string')
  else if V.IsFloat  then Result := CTMStr('float')
  else                    Result := CTMStr('integer');
end;

(* --- abs(n) --- *)
function Builtin_abs(const Args: array of TCTMValue): TCTMValue;
var V: TCTMValue;
begin
  if Length(Args) < 1 then begin Result := CTMInt(0); Exit; end;
  V := Args[0];
  if V.IsFloat then Result := CTMFloat(Abs(V.FVal))
  else Result := CTMInt(Abs(V.IVal));
end;

(* --- round(n) --- *)
function Builtin_round(const Args: array of TCTMValue): TCTMValue;
begin
  if Length(Args) < 1 then begin Result := CTMInt(0); Exit; end;
  Result := CTMInt(Round(Args[0].FVal));
end;

(* --- floor(n) --- *)
function Builtin_floor(const Args: array of TCTMValue): TCTMValue;
begin
  if Length(Args) < 1 then begin Result := CTMInt(0); Exit; end;
  Result := CTMInt(Floor(Args[0].FVal));
end;

(* --- ceil(n) --- *)
function Builtin_ceil(const Args: array of TCTMValue): TCTMValue;
begin
  if Length(Args) < 1 then begin Result := CTMInt(0); Exit; end;
  Result := CTMInt(Ceil(Args[0].FVal));
end;

(* --- pow(base, exp) --- *)
function Builtin_pow(const Args: array of TCTMValue): TCTMValue;
begin
  if Length(Args) < 2 then begin Result := CTMInt(0); Exit; end;
  Result := CTMFloat(Power(Args[0].FVal, Args[1].FVal));
end;

(* --- sqrt(n) --- *)
function Builtin_sqrt(const Args: array of TCTMValue): TCTMValue;
begin
  if Length(Args) < 1 then begin Result := CTMFloat(0); Exit; end;
  Result := CTMFloat(Sqrt(Args[0].FVal));
end;

(* --- max(a, b) --- *)
function Builtin_max(const Args: array of TCTMValue): TCTMValue;
begin
  if Length(Args) < 2 then begin Result := CTMInt(0); Exit; end;
  if Args[0].FVal >= Args[1].FVal then Result := Args[0] else Result := Args[1];
end;

(* --- min(a, b) --- *)
function Builtin_min(const Args: array of TCTMValue): TCTMValue;
begin
  if Length(Args) < 2 then begin Result := CTMInt(0); Exit; end;
  if Args[0].FVal <= Args[1].FVal then Result := Args[0] else Result := Args[1];
end;

(* --- random() --- 0.0..1.0 *)
function Builtin_random(const Args: array of TCTMValue): TCTMValue;
begin
  Result := CTMFloat(Random);
end;

(* --- clamp(value, min, max) --- *)
function Builtin_clamp(const Args: array of TCTMValue): TCTMValue;
var V, Lo, Hi: Double;
begin
  if Length(Args) < 3 then begin Result := CTMFloat(0); Exit; end;
  V := Args[0].FVal; Lo := Args[1].FVal; Hi := Args[2].FVal;
  if V < Lo then V := Lo else if V > Hi then V := Hi;
  if Args[0].IsFloat then Result := CTMFloat(V)
  else Result := CTMInt(Round(V));
end;

(* --- isNum / isStr / isArray / isNull --- type predicates *)
function Builtin_isNum(const Args: array of TCTMValue): TCTMValue;
begin
  if Length(Args) < 1 then begin Result := CTMInt(0); Exit; end;
  Result := CTMInt(IfThen((not Args[0].IsString) and (not Args[0].IsArray), 1, 0));
end;

function Builtin_isStr(const Args: array of TCTMValue): TCTMValue;
begin
  if Length(Args) < 1 then begin Result := CTMInt(0); Exit; end;
  Result := CTMInt(IfThen(Args[0].IsString, 1, 0));
end;

function Builtin_isArray(const Args: array of TCTMValue): TCTMValue;
begin
  if Length(Args) < 1 then begin Result := CTMInt(0); Exit; end;
  Result := CTMInt(IfThen(Args[0].IsArray, 1, 0));
end;

(* --- print variants --- *)
function Builtin_println(const Args: array of TCTMValue): TCTMValue;
var I: Integer; S: string;
begin
  S := '';
  for I := 0 to High(Args) do
  begin
    if I > 0 then S := S + ' ';
    S := S + CTMValueToStr(Args[I]);
  end;
  WriteLn(S);
  Result := CTMStr(S);
end;

(* ---- Register all builtins ---- *)
procedure InitBuiltins;
begin
  Randomize;
  (* String *)
  RegisterBuiltin('len',        @Builtin_len);
  RegisterBuiltin('toUpper',    @Builtin_toUpper);
  RegisterBuiltin('toLower',    @Builtin_toLower);
  RegisterBuiltin('trim',       @Builtin_trim);
  RegisterBuiltin('substr',     @Builtin_substr);
  RegisterBuiltin('charAt',     @Builtin_charAt);
  RegisterBuiltin('indexOf',    @Builtin_indexOf);
  RegisterBuiltin('replace',    @Builtin_replace);
  RegisterBuiltin('split',      @Builtin_split);
  (* Array *)
  RegisterBuiltin('join',       @Builtin_join);
  RegisterBuiltin('push',       @Builtin_push);
  RegisterBuiltin('pop',        @Builtin_pop);
  RegisterBuiltin('slice',      @Builtin_slice);
  (* Type conversion *)
  RegisterBuiltin('parseInt',   @Builtin_parseInt);
  RegisterBuiltin('parseFloat', @Builtin_parseFloat);
  RegisterBuiltin('toString',   @Builtin_toString);
  RegisterBuiltin('typeName',   @Builtin_typeName);
  (* Math *)
  RegisterBuiltin('abs',        @Builtin_abs);
  RegisterBuiltin('round',      @Builtin_round);
  RegisterBuiltin('floor',      @Builtin_floor);
  RegisterBuiltin('ceil',       @Builtin_ceil);
  RegisterBuiltin('pow',        @Builtin_pow);
  RegisterBuiltin('sqrt',       @Builtin_sqrt);
  RegisterBuiltin('max',        @Builtin_max);
  RegisterBuiltin('min',        @Builtin_min);
  RegisterBuiltin('random',     @Builtin_random);
  RegisterBuiltin('clamp',      @Builtin_clamp);
  (* Type predicates *)
  RegisterBuiltin('isNum',      @Builtin_isNum);
  RegisterBuiltin('isStr',      @Builtin_isStr);
  RegisterBuiltin('isArray',    @Builtin_isArray);
  (* I/O *)
  RegisterBuiltin('println',    @Builtin_println);
end;

(* ============================================================
  kfrm UI built-in wrappers
  — These call the exported kfrmplugin.pas API functions.
    Defined after InitBuiltins so they can be registered
    separately by KFrmRegisterBuiltins.
  ============================================================ *)

function Builtin_createWindow(const Args: array of TCTMValue): TCTMValue;
var Idx: Integer;
begin
  if Length(Args) < 1 then begin Result := CTMInt(-1); Exit; end;
  Idx := KFrmFindWindow(Args[0].SVal);
  if Idx < 0 then
    raise Exception.Create('[kfrm] Unknown window: ' + Args[0].SVal);
  Result := CTMInt(Idx);
end;

function Builtin_getValue(const Args: array of TCTMValue): TCTMValue;
begin
  if Length(Args) < 1 then begin Result := CTMStr(''); Exit; end;
  Result := CTMStr(KFrmGetValue(Args[0].SVal));
end;

function Builtin_setValue(const Args: array of TCTMValue): TCTMValue;
begin
  if Length(Args) >= 2 then
    KFrmSetValue(Args[0].SVal, Args[1].SVal);
  Result := CTMInt(0);
end;

function Builtin_closeWindow(const Args: array of TCTMValue): TCTMValue;
begin
  GKFrmActive := -1;
  Result := CTMInt(0);
end;

function Builtin_authenticate(const Args: array of TCTMValue): TCTMValue;
begin
  (* Stub — user overrides by defining authenticate() in their .ctm script *)
  Result := CTMInt(0);
end;

function Builtin_showMainApp(const Args: array of TCTMValue): TCTMValue;
begin
  (* Stub — user overrides by defining showMainApp() in their .ctm script *)
  WriteLn('[kfrm] showMainApp() — override with your own function.');
  Result := CTMInt(0);
end;

procedure KFrmRegisterBuiltins;
begin
  RegisterBuiltin('createWindow',  @Builtin_createWindow);
  RegisterBuiltin('getValue',      @Builtin_getValue);
  RegisterBuiltin('setValue',      @Builtin_setValue);
  RegisterBuiltin('closeWindow',   @Builtin_closeWindow);
  RegisterBuiltin('authenticate',  @Builtin_authenticate);
  RegisterBuiltin('showMainApp',   @Builtin_showMainApp);
end;

(* ============================================================
  Lexer
  ============================================================ *)
function LexChar: Char;
begin
  if GPos <= Length(GSource) then
    Result := GSource[GPos]
  else
    Result := #0;
end;

procedure LexAdvance;
begin
  Inc(GPos);
end;

function IsNativeKeyword(const S: string): Boolean;
var
  I: Integer;
begin
  for I := 0 to High(NativeKeywords) do
    if NativeKeywords[I] = LowerCase(S) then
      Exit(True);
  Result := False;
end;

(* Build a token from source; handles namespace.keyword as a single token *)
function LexNextToken: TToken;
var
  Temp, NS: string;
begin
  (* Skip whitespace *)
  while (LexChar <> #0) and (LexChar in [' ', #9, #10, #13]) do
    LexAdvance;

  (* EOF *)
  if LexChar = #0 then
  begin
    Result.Kind  := tkEOF;
    Result.Value := '';
    Exit;
  end;

  (* Line comment: # ... *)
  if LexChar = '#' then
  begin
    while (LexChar <> #0) and not (LexChar in [#10, #13]) do
      LexAdvance;
    Result := LexNextToken;
    Exit;
  end;

  (* Line comment: // ... *)
  if (LexChar = '/') and (GPos < Length(GSource)) and (GSource[GPos + 1] = '/') then
  begin
    while (LexChar <> #0) and not (LexChar in [#10, #13]) do
      LexAdvance;
    Result := LexNextToken;
    Exit;
  end;

  (* String literal *)
  if LexChar = '"' then
  begin
    LexAdvance;
    Temp := '';
    while (LexChar <> #0) and (LexChar <> '"') do
    begin
      if (LexChar = '\') then
      begin
        LexAdvance;
        case LexChar of
          'n': Temp := Temp + #10;
          't': Temp := Temp + #9;
          else Temp := Temp + LexChar;
        end;
      end
      else
        Temp := Temp + LexChar;
      LexAdvance;
    end;
    if LexChar = '"' then LexAdvance;
    Result.Kind  := tkString;
    Result.Value := Temp;
    Exit;
  end;

  (* Float / integer literal *)
  if LexChar in ['0'..'9'] then
  begin
    Temp := '';
    while LexChar in ['0'..'9'] do
    begin
      Temp := Temp + LexChar;
      LexAdvance;
    end;
    if (LexChar = '.') then
    begin
      Temp := Temp + '.';
      LexAdvance;
      while LexChar in ['0'..'9'] do
      begin
        Temp := Temp + LexChar;
        LexAdvance;
      end;
      Result.Kind := tkFloat;
    end
    else
      Result.Kind := tkNumber;
    Result.Value := Temp;
    Exit;
  end;

  (* Identifier, keyword, or namespace.keyword *)
  if LexChar in ['A'..'Z', 'a'..'z', '_'] then
  begin
    Temp := '';
    while LexChar in ['A'..'Z', 'a'..'z', '0'..'9', '_'] do
    begin
      Temp := Temp + LexChar;
      LexAdvance;
    end;

    (* Namespace accessor: word followed by '.' *)
    if (LexChar = '.') then
    begin
      NS := Temp;
      LexAdvance; (* consume '.' *)
      Temp := '';
      while LexChar in ['A'..'Z', 'a'..'z', '0'..'9', '_'] do
      begin
        Temp := Temp + LexChar;
        LexAdvance;
      end;
      Result.Value := NS + '.' + Temp;
      (* Check plugin registry *)
      if PluginMgr.Handles(Result.Value) then
        Result.Kind := tkKeyword
      else
        Result.Kind := tkIdentifier;
      Exit;
    end;

    (* Plain word *)
    if IsNativeKeyword(LowerCase(Temp)) or PluginMgr.Handles(LowerCase(Temp)) then
      Result.Kind := tkKeyword
    else
      Result.Kind := tkIdentifier;
    Result.Value := Temp;
    Exit;
  end;

  (* Multi-char operators: ++ -- == != <= >= && || *)
  if LexChar in ['<', '>', '!', '+', '-', '&', '|'] then
  begin
    Temp := LexChar;
    LexAdvance;
    if (LexChar = '=') and (Temp[1] in ['<', '>', '!', '+', '-']) then
    begin
      Temp := Temp + '=';
      LexAdvance;
    end
    else if (Temp = '+') and (LexChar = '+') then
    begin
      Temp := '++';
      LexAdvance;
    end
    else if (Temp = '-') and (LexChar = '-') then
    begin
      Temp := '--';
      LexAdvance;
    end
    else if (Temp = '&') and (LexChar = '&') then
    begin
      Temp := '&&';
      LexAdvance;
    end
    else if (Temp = '|') and (LexChar = '|') then
    begin
      Temp := '||';
      LexAdvance;
    end;
    if (LexChar = '=') and (Temp = '=') then
    begin
      Temp := '==';
      LexAdvance;
    end;
    Result.Kind  := tkOperator;
    Result.Value := Temp;
    Exit;
  end;

  (* Single-char operators — exclude / when it starts a // comment *)
  if LexChar in ['*', '=', ';', '(', ')', ',', '[', ']', '{', '}'] then
  begin
    Result.Kind  := tkOperator;
    Result.Value := LexChar;
    LexAdvance;
    Exit;
  end;
  if (LexChar = '/') and
     ((GPos >= Length(GSource)) or (GSource[GPos + 1] <> '/')) then
  begin
    Result.Kind  := tkOperator;
    Result.Value := '/';
    LexAdvance;
    Exit;
  end;

  (* Unrecognised character — skip it *)
  LexAdvance;
  Result := LexNextToken;
end;

(* ============================================================
  Forward declarations for the interpreter context
  ============================================================ *)
function  InterpEvalExpr: TCTMValue; forward;
procedure InterpExecuteStatement; forward;
function  CallFunction(FuncIdx: Integer;
                       const ArgVals: array of TCTMValue): TCTMValue; forward;

(* ============================================================
  ICTMContext implementation
  ============================================================ *)
type
  TInterpreterContext = class(TInterfacedObject, ICTMContext)
  public
    function  Current: TToken;
    function  Advance: TToken;
    procedure Match(Kind: TTokenKind);
    function  EvalExpr: TCTMValue;
    procedure EvalArgs(out Args: array of TCTMValue; Count: Integer);
    function  GetVar(const Name: string): TCTMValue;
    procedure SetVar(const Name: string; const Val: TCTMValue);
    function  VarExists(const Name: string): Boolean;
    procedure Print(const S: string);
    procedure Throw(const Msg: string);
  end;

var
  GContext: ICTMContext;

function TInterpreterContext.Current: TToken;
begin
  Result := GCurrent;
end;

function TInterpreterContext.Advance: TToken;
begin
  GCurrent := LexNextToken;
  Result   := GCurrent;
end;

procedure TInterpreterContext.Match(Kind: TTokenKind);
begin
  if GCurrent.Kind = Kind then
    GCurrent := LexNextToken
  else
    raise Exception.CreateFmt(
      'Expected token type %d, got "%s"', [Ord(Kind), GCurrent.Value]);
end;

function TInterpreterContext.EvalExpr: TCTMValue;
begin
  Result := InterpEvalExpr;
end;

procedure TInterpreterContext.EvalArgs(out Args: array of TCTMValue; Count: Integer);
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    Args[I] := InterpEvalExpr;
end;

function TInterpreterContext.GetVar(const Name: string): TCTMValue;
begin
  Result := SymGet(Name);
end;

procedure TInterpreterContext.SetVar(const Name: string; const Val: TCTMValue);
begin
  SymSet(Name, Val);
end;

function TInterpreterContext.VarExists(const Name: string): Boolean;
begin
  Result := SymFind(Name) >= 0;
end;

procedure TInterpreterContext.Print(const S: string);
begin
  WriteLn(S);
end;

procedure TInterpreterContext.Throw(const Msg: string);
begin
  raise EThrownError.Create(Msg);
end;

(* ============================================================
  Expression evaluator (handles + - * / and precedence)
  ============================================================ *)

(* Forward *)
function InterpPrimary: TCTMValue; forward;
function InterpTerm: TCTMValue; forward;

function InterpPrimary: TCTMValue;
var
  Name      : string;
  V         : TCTMValue;
  FIdx      : Integer;
  AIdx      : Integer;
  Idx       : Int64;
  CallArgs  : array of TCTMValue;
  MethodName: string;
  MethodArgs: array of TCTMValue;
begin
  SetLength(CallArgs, 0);
  SetLength(MethodArgs, 0);
  FIdx := -1;  case GCurrent.Kind of
    tkNumber:
    begin
      Result   := CTMInt(StrToInt64(GCurrent.Value));
      GCurrent := LexNextToken;
    end;

    tkFloat:
    begin
      Result   := CTMFloat(StrToFloat(GCurrent.Value));
      GCurrent := LexNextToken;
    end;

    tkString:
    begin
      Result   := CTMStr(GCurrent.Value);
      GCurrent := LexNextToken;
    end;

    tkIdentifier:
    begin
      Name     := GCurrent.Value;
      GCurrent := LexNextToken;

      (* Function call inside an expression: name(arg, arg, ...) *)
      if (GCurrent.Kind = tkOperator) and (GCurrent.Value = '(') then
      begin
        GCurrent := LexNextToken; (* consume '(' *)
        SetLength(CallArgs, 0);
        while not ((GCurrent.Kind = tkOperator) and (GCurrent.Value = ')')) and
              (GCurrent.Kind <> tkEOF) do
        begin
          SetLength(CallArgs, Length(CallArgs) + 1);
          CallArgs[High(CallArgs)] := InterpEvalExpr;
          if (GCurrent.Kind = tkOperator) and (GCurrent.Value = ',') then
            GCurrent := LexNextToken;
        end;
        if (GCurrent.Kind = tkOperator) and (GCurrent.Value = ')') then
          GCurrent := LexNextToken;

        (* 1. Try user-defined function *)
        FIdx := FuncFind(Name);
        if FIdx >= 0 then
          Result := CallFunction(FIdx, CallArgs)
        else
        begin
          (* 2. Try built-in function *)
          FIdx := BuiltinFind(Name);
          if FIdx >= 0 then
            Result := CallBuiltin(FIdx, CallArgs)
          else
            raise Exception.Create('Undefined function: ' + Name);
        end;
      end
      else
        Result := SymGet(Name);
    end;

    tkOperator:
    begin
      if GCurrent.Value = '(' then
      begin
        GCurrent := LexNextToken; (* consume '(' *)
        Result   := InterpEvalExpr;
        if (GCurrent.Kind = tkOperator) and (GCurrent.Value = ')') then
          GCurrent := LexNextToken
        else
          raise Exception.Create('Expected ")"');
      end
      else if GCurrent.Value = '-' then
      begin
        GCurrent := LexNextToken;
        V        := InterpPrimary;
        if V.IsFloat then
          Result := CTMFloat(-V.FVal)
        else
          Result := CTMInt(-V.IVal);
      end
      (* Array literal: [ expr, expr, ... ] *)
      else if GCurrent.Value = '[' then
      begin
        GCurrent := LexNextToken; (* consume '[' *)
        AIdx := NewArray;
        while not ((GCurrent.Kind = tkOperator) and (GCurrent.Value = ']')) and
              (GCurrent.Kind <> tkEOF) do
        begin
          GArrayHeap[AIdx].Push(InterpEvalExpr);
          if (GCurrent.Kind = tkOperator) and (GCurrent.Value = ',') then
            GCurrent := LexNextToken;
        end;
        if (GCurrent.Kind = tkOperator) and (GCurrent.Value = ']') then
          GCurrent := LexNextToken;
        Result := CTMArr(AIdx);
      end
      else
        raise Exception.Create('Unexpected operator: ' + GCurrent.Value);
    end;

    else
      raise Exception.Create('Invalid expression near: ' + GCurrent.Value);
  end;

  (* Array index access: expr[index] *)
  if (GCurrent.Kind = tkOperator) and (GCurrent.Value = '[') then
  begin
    GCurrent := LexNextToken;
    V := InterpEvalExpr;
    if (GCurrent.Kind = tkOperator) and (GCurrent.Value = ']') then
      GCurrent := LexNextToken;
    if not Result.IsArray then
      raise Exception.Create('Index access on non-array value');
    AIdx := Result.IVal;
    Idx  := V.IVal;
    if (Idx < 0) or (Idx >= GArrayHeap[AIdx].Len) then
      raise Exception.CreateFmt('Array index %d out of bounds (len=%d)',
                                [Idx, GArrayHeap[AIdx].Len]);
    Result := GArrayHeap[AIdx].Items[Idx];
  end;

  (* Method call:  value.method(args)
     e.g. window.show()  window.setTitle("New Title") *)
  while (GCurrent.Kind = tkOperator) and (GCurrent.Value = '.') do
  begin
    GCurrent := LexNextToken; (* consume '.' *)
    if GCurrent.Kind <> tkIdentifier then
      raise Exception.Create('Expected method name after "."');
    MethodName := GCurrent.Value;
    GCurrent   := LexNextToken; (* consume method name *)

    if (GCurrent.Kind = tkOperator) and (GCurrent.Value = '(') then
    begin
      GCurrent := LexNextToken; (* consume '(' *)
      SetLength(MethodArgs, 0);
      while not ((GCurrent.Kind = tkOperator) and (GCurrent.Value = ')')) and
            (GCurrent.Kind <> tkEOF) do
      begin
        SetLength(MethodArgs, Length(MethodArgs) + 1);
        MethodArgs[High(MethodArgs)] := InterpEvalExpr;
        if (GCurrent.Kind = tkOperator) and (GCurrent.Value = ',') then
          GCurrent := LexNextToken;
      end;
      if (GCurrent.Kind = tkOperator) and (GCurrent.Value = ')') then
        GCurrent := LexNextToken;
      Result := DispatchMethod(Result, MethodName, MethodArgs);
    end
    else
      raise Exception.Create('Expected "(" after method name: ' + MethodName);
  end;
end;

function InterpTerm: TCTMValue;
var
  Right: TCTMValue;
  Op   : string;
begin
  Result := InterpPrimary;
  while (GCurrent.Kind = tkOperator) and
        (GCurrent.Value[1] in ['*', '/']) do
  begin
    Op       := GCurrent.Value;
    GCurrent := LexNextToken;
    Right    := InterpPrimary;
    if Op = '*' then
    begin
      if Result.IsFloat or Right.IsFloat then
        Result := CTMFloat(Result.FVal * Right.FVal)
      else
        Result := CTMInt(Result.IVal * Right.IVal);
    end
    else
    begin
      if Right.FVal = 0 then raise Exception.Create('Division by zero');
      Result := CTMFloat(Result.FVal / Right.FVal);
    end;
  end;
end;

(* Additive: + - with string concatenation *)
function InterpAdditive: TCTMValue;
var
  Right: TCTMValue;
  Op   : string;
begin
  Result := InterpTerm;
  while (GCurrent.Kind = tkOperator) and
        (GCurrent.Value[1] in ['+', '-']) and
        (Length(GCurrent.Value) = 1) do
  begin
    Op       := GCurrent.Value;
    GCurrent := LexNextToken;
    Right    := InterpTerm;
    if Op = '+' then
    begin
      if Result.IsString or Right.IsString then
        Result := CTMStr(CTMValueToStr(Result) + CTMValueToStr(Right))
      else if Result.IsFloat or Right.IsFloat then
        Result := CTMFloat(Result.FVal + Right.FVal)
      else
        Result := CTMInt(Result.IVal + Right.IVal);
    end
    else
    begin
      if Result.IsFloat or Right.IsFloat then
        Result := CTMFloat(Result.FVal - Right.FVal)
      else
        Result := CTMInt(Result.IVal - Right.IVal);
    end;
  end;
end;

(* Comparison: < > <= >= == != *)
function InterpComparison: TCTMValue;
var
  Right: TCTMValue;
  Op   : string;
  Cmp  : Boolean;
begin
  Result := InterpAdditive;
  while (GCurrent.Kind = tkOperator) and
        (GCurrent.Value[1] in ['<', '>', '=', '!']) do
  begin
    Op := GCurrent.Value;
    (* Only consume known comparison ops; leave bare '=' for assignment *)
    if not ((Op = '<') or (Op = '>') or (Op = '<=') or
            (Op = '>=') or (Op = '==') or (Op = '!=')) then Break;
    GCurrent := LexNextToken;
    Right := InterpAdditive;
    case Op of
      '<' : Cmp := Result.FVal <  Right.FVal;
      '>' : Cmp := Result.FVal >  Right.FVal;
      '<=' : Cmp := Result.FVal <= Right.FVal;
      '>=' : Cmp := Result.FVal >= Right.FVal;
      '==' : Cmp := (Result.IsString and Right.IsString and (Result.SVal = Right.SVal))
                    or ((not Result.IsString) and (Result.FVal = Right.FVal));
      '!=' : Cmp := not ((Result.IsString and Right.IsString and (Result.SVal = Right.SVal))
                    or ((not Result.IsString) and (Result.FVal = Right.FVal)));
      else   Cmp := False;
    end;
    if Cmp then Result := CTMInt(1) else Result := CTMInt(0);
  end;
end;

function InterpEvalExpr: TCTMValue;
var
  Right: TCTMValue;
  Op   : string;
begin
  Result := InterpComparison;
  (* Logical AND / OR — short-circuit evaluation *)
  while (GCurrent.Kind = tkOperator) and
        ((GCurrent.Value = '&&') or (GCurrent.Value = '||')) do
  begin
    Op       := GCurrent.Value;
    GCurrent := LexNextToken;
    Right    := InterpComparison;
    if Op = '&&' then
    begin
      if (Result.IVal <> 0) and (Right.IVal <> 0) then
        Result := CTMInt(1)
      else
        Result := CTMInt(0);
    end
    else (* || *)
    begin
      if (Result.IVal <> 0) or (Right.IVal <> 0) then
        Result := CTMInt(1)
      else
        Result := CTMInt(0);
    end;
  end;
end;

(* ============================================================
  Function definition parser
  — parses:  function name(p1, p2) { body }
  ============================================================ *)
procedure ParseFunctionDef;
var
  FName   : string;
  FIdx    : Integer;
  PCount  : Integer;
  Body    : string;
  Depth   : Integer;
  BodyStart, BodyEnd: Integer;
  RawPos  : Integer;
begin
  (* function name ( params ) { body } *)

  (* Read function name *)
  if GCurrent.Kind <> tkIdentifier then
    raise Exception.Create('Expected function name after "function"');
  FName    := GCurrent.Value;
  GCurrent := LexNextToken;

  (* Consume '(' *)
  if not ((GCurrent.Kind = tkOperator) and (GCurrent.Value = '(')) then
    raise Exception.Create('Expected "(" after function name: ' + FName);
  GCurrent := LexNextToken;

  (* Register or update function entry *)
  FIdx := FuncFind(FName);
  if FIdx < 0 then
  begin
    if GFuncCount >= MAX_FUNCS then
      raise Exception.Create('Too many functions defined');
    FIdx := GFuncCount;
    Inc(GFuncCount);
  end;
  GFuncs[FIdx].FuncName   := FName;
  GFuncs[FIdx].ParamCount := 0;

  (* Read parameter names *)
  PCount := 0;
  while not ((GCurrent.Kind = tkOperator) and (GCurrent.Value = ')')) and
        (GCurrent.Kind <> tkEOF) do
  begin
    if GCurrent.Kind <> tkIdentifier then
      raise Exception.Create('Expected parameter name in function: ' + FName);
    if PCount >= MAX_PARAMS then
      raise Exception.Create('Too many parameters in function: ' + FName);
    GFuncs[FIdx].Params[PCount] := GCurrent.Value;
    Inc(PCount);
    GCurrent := LexNextToken;
    if (GCurrent.Kind = tkOperator) and (GCurrent.Value = ',') then
      GCurrent := LexNextToken;
  end;
  GFuncs[FIdx].ParamCount := PCount;

  (* Consume ')' *)
  if not ((GCurrent.Kind = tkOperator) and (GCurrent.Value = ')')) then
    raise Exception.Create('Expected ")" to close parameter list of: ' + FName);
  GCurrent := LexNextToken;

  (* Consume '{' *)
  if not ((GCurrent.Kind = tkOperator) and (GCurrent.Value = '{')) then
    raise Exception.Create('Expected "{" to open body of: ' + FName);
  GCurrent := LexNextToken;

  (* Capture body source text up to matching closing brace by scanning GSource directly.
     GPos now points to the character after the opening brace was consumed by LexNextToken.
     Re-scan from current GPos to find the matching closing brace. *)
  BodyStart := GPos - 1;   (* rewind one: LexNextToken already advanced past one char *)

  (* Walk raw source to find matching closing brace *)
  RawPos := GPos;
  Body  := '';
  Depth := 1;

  (* The token stream already consumed the first opening brace — walk raw chars now *)
  while (RawPos <= Length(GSource)) and (Depth > 0) do
  begin
    if GSource[RawPos] = '{' then
    begin
      Inc(Depth);
      Body := Body + GSource[RawPos];
    end
    else if GSource[RawPos] = '}' then
    begin
      Dec(Depth);
      if Depth > 0 then
        Body := Body + GSource[RawPos];
    end
    else
      Body := Body + GSource[RawPos];
    Inc(RawPos);
  end;

  GFuncs[FIdx].Body := Body;

  (* Advance the token stream past the body and closing brace *)
  GPos     := RawPos;
  GCurrent := LexNextToken;
end;

(* ============================================================
  Function call executor
  — saves/restores symbol table for local scope
  ============================================================ *)
function CallFunction(FuncIdx: Integer;
                      const ArgVals: array of TCTMValue): TCTMValue;
var
  SavedSymbols : array[0..MAX_SYMBOLS - 1] of TSymbolEntry;
  SavedCount   : Integer;
  SavedSource  : string;
  SavedPos     : Integer;
  SavedCurrent : TToken;
  I            : Integer;
  F            : TFuncEntry;
begin
  Result := CTMInt(0);   (* default return value *)

  F := GFuncs[FuncIdx];

  if Length(ArgVals) <> F.ParamCount then
    raise Exception.CreateFmt(
      'Function "%s" expects %d argument(s), got %d',
      [F.FuncName, F.ParamCount, Length(ArgVals)]);

  (* Save global interpreter state *)
  SavedCount  := GSymCount;
  for I := 0 to GSymCount - 1 do
    SavedSymbols[I] := GSymbols[I];
  SavedSource  := GSource;
  SavedPos     := GPos;
  SavedCurrent := GCurrent;

  (* Bind parameters as local variables (they shadow globals) *)
  for I := 0 to F.ParamCount - 1 do
    SymSet(F.Params[I], ArgVals[I]);

  (* Execute the function body *)
  GSource  := F.Body;
  GPos     := 1;
  GCurrent := LexNextToken;

  try
    while GCurrent.Kind <> tkEOF do
      InterpExecuteStatement;
  except
    on E: EReturnSignal do
      Result := E.RetVal;
  end;

  (* Restore global interpreter state *)
  GSource  := SavedSource;
  GPos     := SavedPos;
  GCurrent := SavedCurrent;
  GSymCount := SavedCount;
  for I := 0 to SavedCount - 1 do
    GSymbols[I] := SavedSymbols[I];
end;

(* ============================================================
  CTM Pull
  ============================================================ *)
function RunCommand(const Cmd: string; Args: array of string;
                    out Output: string): Integer;
var
  P   : TProcess;
  Buf : array[0..4095] of Byte;
  N   : LongInt;
begin
  P := TProcess.Create(nil);
  try
    P.Executable := Cmd;
    P.Parameters.AddStrings(Args);
    P.Options := [poUsePipes, poStderrToOutPut];
    P.Execute;
    Output := '';
    repeat
      N := P.Output.Read(Buf, SizeOf(Buf));
      if N > 0 then
        Output := Output + Copy(PChar(@Buf[0]), 1, N);
    until N = 0;
    P.WaitOnExit;
    Result := P.ExitCode;
  finally
    P.Free;
  end;
end;

procedure CTMPull;
var
  Out     : string;
  Code    : Integer;
  PlugDir : string;
begin
  PlugDir := IncludeTrailingPathDelimiter(GetCurrentDir) + PLUGINS_DIR;
  WriteLn('');
  WriteLn('=== CTM Pull ===');
  WriteLn('Repo : ', PLUGINS_REPO_URL);
  WriteLn('Dir  : ', PlugDir);
  if DirectoryExists(PlugDir) and
     DirectoryExists(IncludeTrailingPathDelimiter(PlugDir) + '.git') then
  begin
    WriteLn('Updating existing clone...');
    Code := RunCommand('git', ['-C', PlugDir, 'pull', '--rebase'], Out);
  end
  else
  begin
    WriteLn('Cloning repository...');
    Code := RunCommand('git', ['clone', PLUGINS_REPO_URL, PlugDir], Out);
  end;
  if Out <> '' then WriteLn(Trim(Out));
  if Code = 0 then
    WriteLn('Plugins up to date.')
  else
    WriteLn('Warning: git exited with code ', Code);
  WriteLn('');
end;

(* ============================================================
  Statement executor
  ============================================================ *)
procedure InterpExecuteStatement;
var
  KW       : string;
  VarName  : string;
  Val      : TCTMValue;
  Plugin   : TCTMPlugin;
  CallName : string;
  SavePos  : Integer;
  SaveTok  : TToken;
  FIdx     : Integer;
  CallArgs : array of TCTMValue;
  (* while loop *)
  CondPos  : Integer;
  CondTok  : TToken;
  BodyStr  : string;
  D        : Integer;
  RP       : Integer;
  SaveSrc  : string;
  SavePos2 : Integer;
  SaveTok2 : TToken;
  (* for loop *)
  IterName : string;
  CondPos2 : Integer;
  CondTok2 : TToken;
  IncrPos  : Integer;
  IncrTok  : TToken;
  PD       : Integer;
  ForBody  : string;
  FD       : Integer;
  FRP      : Integer;
  FSaveSrc : string;
  FSavePos : Integer;
  FSaveTok : TToken;
  (* foreach loop *)
  ElemName  : string;
  FEBody    : string;
  FED       : Integer;
  FERP      : Integer;
  FESaveSrc : string;
  FESavePos : Integer;
  FESaveTok : TToken;
  Arr       : TCTMArray;
  FEI       : Integer;
  (* try / catch / finally *)
  TryBody     : string;
  CatchVar    : string;
  CatchBody   : string;
  FinallyBody : string;
  ErrMsg      : string;
  TRP         : Integer;
  TD          : Integer;
  TSaveSrc    : string;
  TSavePos    : Integer;
  TSaveTok    : TToken;
  (* import *)
  ImportFile  : string;
  Ext         : string;
begin
  SetLength(CallArgs, 0); (* initialise managed array — suppress hint 5091 *)
  (* Skip stray semicolons *)
  if (GCurrent.Kind = tkOperator) and (GCurrent.Value = ';') then
  begin
    GCurrent := LexNextToken;
    Exit;
  end;

  if GCurrent.Kind = tkEOF then Exit;

  (* ---- Statement-level: identifier ++ / -- / = / function-call ---- *)
  if GCurrent.Kind = tkIdentifier then
  begin
    CallName := GCurrent.Value;
    SavePos  := GPos;
    SaveTok  := GCurrent;
    GCurrent := LexNextToken;

    (* i++ *)
    if (GCurrent.Kind = tkOperator) and (GCurrent.Value = '++') then
    begin
      Val := SymGet(CallName);
      SymSet(CallName, CTMInt(Val.IVal + 1));
      GCurrent := LexNextToken;
      if (GCurrent.Kind = tkOperator) and (GCurrent.Value = ';') then
        GCurrent := LexNextToken;
      Exit;
    end;

    (* i-- *)
    if (GCurrent.Kind = tkOperator) and (GCurrent.Value = '--') then
    begin
      Val := SymGet(CallName);
      SymSet(CallName, CTMInt(Val.IVal - 1));
      GCurrent := LexNextToken;
      if (GCurrent.Kind = tkOperator) and (GCurrent.Value = ';') then
        GCurrent := LexNextToken;
      Exit;
    end;

    (* name(args) — function call statement *)
    if (GCurrent.Kind = tkOperator) and (GCurrent.Value = '(') then
    begin
      GCurrent := LexNextToken;
      SetLength(CallArgs, 0);
      while not ((GCurrent.Kind = tkOperator) and (GCurrent.Value = ')')) and
            (GCurrent.Kind <> tkEOF) do
      begin
        SetLength(CallArgs, Length(CallArgs) + 1);
        CallArgs[High(CallArgs)] := InterpEvalExpr;
        if (GCurrent.Kind = tkOperator) and (GCurrent.Value = ',') then
          GCurrent := LexNextToken;
      end;
      if (GCurrent.Kind = tkOperator) and (GCurrent.Value = ')') then
        GCurrent := LexNextToken;
      if (GCurrent.Kind = tkOperator) and (GCurrent.Value = ';') then
        GCurrent := LexNextToken;
      FIdx := FuncFind(CallName);
      if FIdx >= 0 then
        CallFunction(FIdx, CallArgs)
      else
      begin
        FIdx := BuiltinFind(CallName);
        if FIdx >= 0 then
          CallBuiltin(FIdx, CallArgs)
        else
          raise Exception.Create('Undefined function: ' + CallName);
      end;
      Exit;
    end;

    (* Not a special form — restore and fall through *)
    GPos     := SavePos;
    GCurrent := SaveTok;
  end;

  if GCurrent.Kind <> tkKeyword then
  begin
    WriteLn('Warning: unexpected "', GCurrent.Value, '" — skipping.');
    GCurrent := LexNextToken;
    Exit;
  end;

  KW := LowerCase(GCurrent.Value);
  GCurrent := LexNextToken;   (* consume keyword *)

  (* ---- Native keywords ---- *)

  if KW = 'let' then
  begin
    (* let <var> = <expr> *)
    VarName  := GCurrent.Value;
    GCurrent := LexNextToken;               // consume identifier
    if (GCurrent.Kind = tkOperator) and (GCurrent.Value = '=') then
      GCurrent := LexNextToken;             // consume '='
    Val := InterpEvalExpr;
    SymSet(VarName, Val);
  end

  else if KW = 'print' then
  begin
    if GCurrent.Kind = tkString then
    begin
      WriteLn(GCurrent.Value);
      GCurrent := LexNextToken;
    end
    else
    begin
      Val := InterpEvalExpr;
      WriteLn(CTMValueToStr(Val));
    end;
  end

  else if (KW = 'pull') or (KW = 'update') then
    CTMPull

  else if KW = 'if' then
  begin
    (* Minimal if: if <expr> ... end *)
    Val := InterpEvalExpr;
    if (Val.IVal = 0) and not Val.IsFloat then
    begin
      (* Skip to 'end' *)
      while (GCurrent.Kind <> tkEOF) and
            not ((GCurrent.Kind = tkKeyword) and
                 (LowerCase(GCurrent.Value) = 'end')) do
        GCurrent := LexNextToken;
      if GCurrent.Kind <> tkEOF then
        GCurrent := LexNextToken;
    end;
  end

  else if KW = 'end' then
    (* end of if block — nothing to do here *)

  else if KW = 'break' then
  begin
    if (GCurrent.Kind = tkOperator) and (GCurrent.Value = ';') then
      GCurrent := LexNextToken;
    raise EBreakSignal.Create('break');
  end

  else if KW = 'continue' then
  begin
    if (GCurrent.Kind = tkOperator) and (GCurrent.Value = ';') then
      GCurrent := LexNextToken;
    raise EContinueSignal.Create('continue');
  end

  (* ----------------------------------------------------------------
     while (cond) { body }
     ---------------------------------------------------------------- *)
  else if KW = 'while' then
  begin
    (* consume optional '(' *)
    if (GCurrent.Kind = tkOperator) and (GCurrent.Value = '(') then
      GCurrent := LexNextToken;

    (* Save position of condition for re-evaluation *)
    CondPos := GPos;
    CondTok := GCurrent;

    (* Evaluate condition once to skip if false right away *)
    Val := InterpEvalExpr;

    (* consume optional ')' *)
    if (GCurrent.Kind = tkOperator) and (GCurrent.Value = ')') then
      GCurrent := LexNextToken;

    (* Capture body between { } *)
    if not ((GCurrent.Kind = tkOperator) and (GCurrent.Value = '{')) then
      raise Exception.Create('Expected "{" after while condition');
    GCurrent := LexNextToken; (* consume '{' *)

    BodyStr := '';
    D       := 1;
    RP      := GPos;
    while (RP <= Length(GSource)) and (D > 0) do
    begin
      if GSource[RP] = '{' then begin Inc(D); BodyStr := BodyStr + GSource[RP]; end
      else if GSource[RP] = '}' then begin Dec(D); if D > 0 then BodyStr := BodyStr + GSource[RP]; end
      else BodyStr := BodyStr + GSource[RP];
      Inc(RP);
    end;
    GPos     := RP;
    GCurrent := LexNextToken;

    (* Execute loop *)
    SaveSrc := GSource;
    SavePos2 := GPos;
    SaveTok2 := GCurrent;

    while Val.IVal <> 0 do
    begin
      GSource  := BodyStr;
      GPos     := 1;
      GCurrent := LexNextToken;
      try
        while GCurrent.Kind <> tkEOF do
          InterpExecuteStatement;
      except
        on EBreakSignal    do Break;
        on EContinueSignal do (* just re-evaluate condition *) ;
      end;

      (* Re-evaluate condition *)
      GSource  := SaveSrc;
      GPos     := CondPos;
      GCurrent := CondTok;
      Val := InterpEvalExpr;
      if (GCurrent.Kind = tkOperator) and (GCurrent.Value = ')') then
        GCurrent := LexNextToken;
    end;

    GSource  := SaveSrc;
    GPos     := SavePos2;
    GCurrent := SaveTok2;
  end

  (* ----------------------------------------------------------------
     for (var i = 0; i < n; i++) { body }
     ---------------------------------------------------------------- *)
  else if KW = 'for' then
  begin
    (* consume '(' *)
    if (GCurrent.Kind = tkOperator) and (GCurrent.Value = '(') then
      GCurrent := LexNextToken;

    (* Init: var i = expr or i = expr *)
    if (GCurrent.Kind = tkKeyword) and
       ((LowerCase(GCurrent.Value) = 'var') or (LowerCase(GCurrent.Value) = 'let')) then
      GCurrent := LexNextToken;
    IterName := GCurrent.Value;
    GCurrent := LexNextToken;
    if (GCurrent.Kind = tkOperator) and (GCurrent.Value = '=') then
      GCurrent := LexNextToken;
    Val := InterpEvalExpr;
    SymSet(IterName, Val);
    (* consume ';' *)
    if (GCurrent.Kind = tkOperator) and (GCurrent.Value = ';') then
      GCurrent := LexNextToken;

    (* Save condition start *)
    CondPos2 := GPos;
    CondTok2 := GCurrent;

    (* Parse condition, consume ';', then parse increment, consume ')' *)
    (* We need to capture both condition text and increment text *)
    (* Evaluate condition *)
    Val := InterpEvalExpr;
    if (GCurrent.Kind = tkOperator) and (GCurrent.Value = ';') then
      GCurrent := LexNextToken;

    (* Save increment start *)
    IncrPos := GPos;
    IncrTok := GCurrent;

    (* Skip the increment expression to get past ')' *)
    PD := 0;
    while GCurrent.Kind <> tkEOF do
    begin
      if (GCurrent.Kind = tkOperator) and (GCurrent.Value = '(') then Inc(PD);
      if (GCurrent.Kind = tkOperator) and (GCurrent.Value = ')') then
      begin
        if PD = 0 then begin GCurrent := LexNextToken; Break; end;
        Dec(PD);
      end;
      GCurrent := LexNextToken;
    end;

    (* Capture body *)
    if not ((GCurrent.Kind = tkOperator) and (GCurrent.Value = '{')) then
      raise Exception.Create('Expected "{" for for-loop body');
    GCurrent := LexNextToken;
    ForBody := '';
    FD      := 1;
    FRP     := GPos;
    while (FRP <= Length(GSource)) and (FD > 0) do
    begin
      if GSource[FRP] = '{' then begin Inc(FD); ForBody := ForBody + GSource[FRP]; end
      else if GSource[FRP] = '}' then begin Dec(FD); if FD > 0 then ForBody := ForBody + GSource[FRP]; end
      else ForBody := ForBody + GSource[FRP];
      Inc(FRP);
    end;
    GPos     := FRP;
    GCurrent := LexNextToken;

    FSaveSrc  := GSource;
    FSavePos  := GPos;
    FSaveTok  := GCurrent;

    while Val.IVal <> 0 do
    begin
      (* Execute body *)
      GSource  := ForBody;
      GPos     := 1;
      GCurrent := LexNextToken;
      try
        while GCurrent.Kind <> tkEOF do
          InterpExecuteStatement;
      except
        on EBreakSignal    do begin Val := CTMInt(0); Break; end;
        on EContinueSignal do (* fall through to increment *) ;
      end;
      if Val.IVal = 0 then Break;

      (* Execute increment: restore source, go to increment position *)
      GSource  := FSaveSrc;
      GPos     := IncrPos;
      GCurrent := IncrTok;
      InterpExecuteStatement;  (* e.g. i++ *)

      (* Re-evaluate condition *)
      GSource  := FSaveSrc;
      GPos     := CondPos2;
      GCurrent := CondTok2;
      Val := InterpEvalExpr;
      (* skip ';' after condition *)
      if (GCurrent.Kind = tkOperator) and (GCurrent.Value = ';') then
        GCurrent := LexNextToken;
    end;

    GSource  := FSaveSrc;
    GPos     := FSavePos;
    GCurrent := FSaveTok;
  end

  (* ----------------------------------------------------------------
     foreach fruit in fruits { body }
     ---------------------------------------------------------------- *)
  else if KW = 'foreach' then
  begin
    ElemName := GCurrent.Value;   (* element variable name *)
    GCurrent := LexNextToken;

    (* consume 'in' keyword *)
    if (GCurrent.Kind = tkKeyword) and (LowerCase(GCurrent.Value) = 'in') then
      GCurrent := LexNextToken
    else
      raise Exception.Create('Expected "in" after foreach variable');

    (* Evaluate the collection expression *)
    Val := InterpEvalExpr;
    if not Val.IsArray then
      raise Exception.Create('foreach requires an array, got: ' + CTMValueToStr(Val));

    (* consume '{' and capture body *)
    if not ((GCurrent.Kind = tkOperator) and (GCurrent.Value = '{')) then
      raise Exception.Create('Expected "{" after foreach collection');
    GCurrent := LexNextToken;

    FEBody := '';
    FED    := 1;
    FERP   := GPos;
    while (FERP <= Length(GSource)) and (FED > 0) do
    begin
      if GSource[FERP] = '{' then begin Inc(FED); FEBody := FEBody + GSource[FERP]; end
      else if GSource[FERP] = '}' then begin Dec(FED); if FED > 0 then FEBody := FEBody + GSource[FERP]; end
      else FEBody := FEBody + GSource[FERP];
      Inc(FERP);
    end;
    GPos     := FERP;
    GCurrent := LexNextToken;

    FESaveSrc := GSource;
    FESavePos := GPos;
    FESaveTok := GCurrent;
    Arr := GArrayHeap[Val.IVal];

    for FEI := 0 to Arr.Len - 1 do
    begin
      SymSet(ElemName, Arr.Items[FEI]);
      GSource  := FEBody;
      GPos     := 1;
      GCurrent := LexNextToken;
      try
        while GCurrent.Kind <> tkEOF do
          InterpExecuteStatement;
      except
        on EBreakSignal    do Break;
        on EContinueSignal do (* continue to next element *) ;
      end;
    end;

    GSource  := FESaveSrc;
    GPos     := FESavePos;
    GCurrent := FESaveTok;
  end

  else if KW = 'function' then
    ParseFunctionDef

  else if KW = 'import' then
  begin
    (* import "filename.kfrm"  — load UI form definitions *)
    Val := InterpEvalExpr;
    if (GCurrent.Kind = tkOperator) and (GCurrent.Value = ';') then
      GCurrent := LexNextToken;
    ImportFile := Val.SVal;
    Ext := LowerCase(ExtractFileExt(ImportFile));
    if Ext = '.kfrm' then
    begin
      try
        KFrmLoadFile(ImportFile);
        WriteLn('[import] Loaded: ', ImportFile);
      except
        on E: Exception do
          WriteLn('[import] Error: ', E.Message);
      end;
    end
    else
      WriteLn('[import] Unknown file type: ', ImportFile);
  end

  else if (KW = 'var') or (KW = 'let') then
  begin
    (* var / let <name> = <expr> *)
    VarName  := GCurrent.Value;
    GCurrent := LexNextToken;
    if (GCurrent.Kind = tkOperator) and (GCurrent.Value = '=') then
      GCurrent := LexNextToken;
    Val := InterpEvalExpr;
    (* Consume optional semicolon *)
    if (GCurrent.Kind = tkOperator) and (GCurrent.Value = ';') then
      GCurrent := LexNextToken;
    SymSet(VarName, Val);
  end

  else if KW = 'return' then
  begin
    (* return [expr] *)
    if GCurrent.Kind in [tkIdentifier, tkNumber, tkFloat, tkString, tkOperator] then
      Val := InterpEvalExpr
    else
      Val := CTMInt(0);
    (* Consume optional semicolon *)
    if (GCurrent.Kind = tkOperator) and (GCurrent.Value = ';') then
      GCurrent := LexNextToken;
    raise EReturnSignal.Create(Val);
  end

  (* ----------------------------------------------------------------
     throw expr;
     Raises an EThrownError caught by the nearest try/catch block.
     ---------------------------------------------------------------- *)
  else if KW = 'throw' then
  begin
    if GCurrent.Kind in [tkIdentifier, tkNumber, tkFloat, tkString, tkOperator] then
      Val := InterpEvalExpr
    else
      Val := CTMStr('error');
    if (GCurrent.Kind = tkOperator) and (GCurrent.Value = ';') then
      GCurrent := LexNextToken;
    raise EThrownError.Create(CTMValueToStr(Val));
  end

  (* ----------------------------------------------------------------
     try { body } catch (errVar) { handler } [finally { cleanup }]

     Catches:
       • EThrownError  — raised by   throw expr
       • Exception     — any Pascal/plugin runtime error
     The catch variable receives the error message as a string.
     finally always runs whether an error occurred or not.
     ---------------------------------------------------------------- *)
  else if KW = 'try' then
  begin
    (* ---- Capture try body ---- *)
    if not ((GCurrent.Kind = tkOperator) and (GCurrent.Value = '{')) then
      raise Exception.Create('Expected "{" after try');
    GCurrent := LexNextToken;
    TryBody := '';
    TD := 1;
    TRP := GPos;
    while (TRP <= Length(GSource)) and (TD > 0) do
    begin
      if GSource[TRP] = '{' then begin Inc(TD); TryBody := TryBody + GSource[TRP]; end
      else if GSource[TRP] = '}' then begin Dec(TD); if TD > 0 then TryBody := TryBody + GSource[TRP]; end
      else TryBody := TryBody + GSource[TRP];
      Inc(TRP);
    end;
    GPos := TRP;
    GCurrent := LexNextToken;

    (* ---- Parse catch (errVar) { body } ---- *)
    CatchVar  := 'error';
    CatchBody := '';
    if (GCurrent.Kind = tkKeyword) and (LowerCase(GCurrent.Value) = 'catch') then
    begin
      GCurrent := LexNextToken;
      (* optional (errVar) *)
      if (GCurrent.Kind = tkOperator) and (GCurrent.Value = '(') then
      begin
        GCurrent := LexNextToken;
        if GCurrent.Kind = tkIdentifier then
        begin
          CatchVar := GCurrent.Value;
          GCurrent := LexNextToken;
        end;
        if (GCurrent.Kind = tkOperator) and (GCurrent.Value = ')') then
          GCurrent := LexNextToken;
      end;
      if not ((GCurrent.Kind = tkOperator) and (GCurrent.Value = '{')) then
        raise Exception.Create('Expected "{" after catch');
      GCurrent := LexNextToken;
      TD := 1;
      TRP := GPos;
      while (TRP <= Length(GSource)) and (TD > 0) do
      begin
        if GSource[TRP] = '{' then begin Inc(TD); CatchBody := CatchBody + GSource[TRP]; end
        else if GSource[TRP] = '}' then begin Dec(TD); if TD > 0 then CatchBody := CatchBody + GSource[TRP]; end
        else CatchBody := CatchBody + GSource[TRP];
        Inc(TRP);
      end;
      GPos := TRP;
      GCurrent := LexNextToken;
    end;

    (* ---- Optional finally { body } ---- *)
    FinallyBody := '';
    if (GCurrent.Kind = tkKeyword) and (LowerCase(GCurrent.Value) = 'finally') then
    begin
      GCurrent := LexNextToken;
      if not ((GCurrent.Kind = tkOperator) and (GCurrent.Value = '{')) then
        raise Exception.Create('Expected "{" after finally');
      GCurrent := LexNextToken;
      TD := 1;
      TRP := GPos;
      while (TRP <= Length(GSource)) and (TD > 0) do
      begin
        if GSource[TRP] = '{' then begin Inc(TD); FinallyBody := FinallyBody + GSource[TRP]; end
        else if GSource[TRP] = '}' then begin Dec(TD); if TD > 0 then FinallyBody := FinallyBody + GSource[TRP]; end
        else FinallyBody := FinallyBody + GSource[TRP];
        Inc(TRP);
      end;
      GPos := TRP;
      GCurrent := LexNextToken;
    end;

    (* ---- Save outer lexer state ---- *)
    TSaveSrc := GSource;
    TSavePos := GPos;
    TSaveTok := GCurrent;

    (* ---- Execute try body ---- *)
    ErrMsg := '';
    GSource  := TryBody;
    GPos     := 1;
    GCurrent := LexNextToken;
    try
      while GCurrent.Kind <> tkEOF do
        InterpExecuteStatement;
    except
      on E: EThrownError do ErrMsg := E.ErrVal;
      on E: EReturnSignal do
      begin
        (* re-raise return signals — they must propagate out *)
        GSource  := TSaveSrc;
        GPos     := TSavePos;
        GCurrent := TSaveTok;
        if FinallyBody <> '' then
        begin
          GSource  := FinallyBody;
          GPos     := 1;
          GCurrent := LexNextToken;
          try
            while GCurrent.Kind <> tkEOF do InterpExecuteStatement;
          except end;
        end;
        raise;
      end;
      on E: Exception do ErrMsg := E.Message;
    end;

    (* ---- Execute catch body if an error occurred ---- *)
    if (ErrMsg <> '') and (CatchBody <> '') then
    begin
      SymSet(CatchVar, CTMStr(ErrMsg));
      GSource  := CatchBody;
      GPos     := 1;
      GCurrent := LexNextToken;
      try
        while GCurrent.Kind <> tkEOF do
          InterpExecuteStatement;
      except
        on E: EReturnSignal do
        begin
          GSource  := TSaveSrc;
          GPos     := TSavePos;
          GCurrent := TSaveTok;
          if FinallyBody <> '' then
          begin
            GSource  := FinallyBody;
            GPos     := 1;
            GCurrent := LexNextToken;
            try while GCurrent.Kind <> tkEOF do InterpExecuteStatement; except end;
          end;
          raise;
        end;
      end;
    end;

    (* ---- Always execute finally ---- *)
    if FinallyBody <> '' then
    begin
      GSource  := FinallyBody;
      GPos     := 1;
      GCurrent := LexNextToken;
      try
        while GCurrent.Kind <> tkEOF do
          InterpExecuteStatement;
      except end;
    end;

    (* ---- Restore outer lexer state ---- *)
    GSource  := TSaveSrc;
    GPos     := TSavePos;
    GCurrent := TSaveTok;
  end

  else
  begin
    (* ---- Plugin dispatch ---- *)
    Plugin := PluginMgr.FindPlugin(KW);
    if Plugin <> nil then
      Plugin.Execute(PluginMgr.StripNamespace(KW), GContext)
    else
      raise Exception.Create('Unknown keyword: ' + KW);
  end;
end;

(* ============================================================
  Main parse loop
  ============================================================ *)
procedure Parse;
begin
  GCurrent := LexNextToken;
  while GCurrent.Kind <> tkEOF do
    InterpExecuteStatement;
end;

(* ============================================================
  kfrm button onClick callback — bridges form buttons to CTM
  ============================================================ *)
procedure KFrmExecuteCallback(const FuncName: string);
var
  FIdx_  : Integer;
  NoArgs : array of TCTMValue;
begin
  SetLength(NoArgs, 0);
  FIdx_ := FuncFind(FuncName);
  if FIdx_ >= 0 then
    CallFunction(FIdx_, NoArgs)
  else
  begin
    FIdx_ := BuiltinFind(FuncName);
    if FIdx_ >= 0 then
      CallBuiltin(FIdx_, NoArgs)
    else
      WriteLn('[kfrm] onClick function not found: ', FuncName);
  end;
end;

(* ============================================================
  Entry point
  ============================================================ *)
var
  FileName          : string;
  I                 : Integer;
  HasPull, HasPlugins, HasEdit: Boolean;
  EditFile          : string;

begin
  GContext := TInterpreterContext.Create;
  PluginMgr.InitAll;
  InitBuiltins;
  KFrmRegisterBuiltins;

  (* Wire kfrm button callbacks to the CTM function executor *)
  KFrmSetCallback(@KFrmExecuteCallback);

  (* ---- Standalone flags ---- *)
  HasPull    := False;
  HasPlugins := False;
  HasEdit    := False;
  EditFile   := '';

  for I := 1 to ParamCount do
  begin
    if (ParamStr(I) = 'pull') or (ParamStr(I) = '--pull') or
       (ParamStr(I) = 'update') or (ParamStr(I) = '--update') then
      HasPull := True;
    if (ParamStr(I) = '--plugins') or (ParamStr(I) = 'plugins') then
      HasPlugins := True;
    (* :edit  accepted as first argument only *)
    if (I = 1) and ((ParamStr(I) = ':edit') or (ParamStr(I) = '--edit')) then
    begin
      HasEdit  := True;
      (* optional filename is the next argument *)
      if ParamCount >= 2 then
        EditFile := ParamStr(2);
    end;
  end;

  if HasPull then
  begin
    CTMPull;
    PluginMgr.FinalizeAll;
    Halt(0);
  end;

  if HasPlugins then
  begin
    PluginMgr.ListPlugins;
    PluginMgr.FinalizeAll;
    Halt(0);
  end;

  (* ---- :edit — open the CLI editor ---- *)
  if HasEdit then
  begin
    PluginMgr.FinalizeAll;   (* editor does not need the interpreter runtime *)
    OpenCTMEditor(EditFile); (* EditFile is '' for a new empty buffer *)
    Halt(0);
  end;

  (* ---- Help ---- *)
  if ParamCount < 1 then
  begin
    WriteLn('CTM Interpreter  (plugin edition)');
    WriteLn('');
    WriteLn('Usage:');
    WriteLn('  ctminterpreter <file.ctm>         Run a CTM script');
    WriteLn('  ctminterpreter :edit              Open editor (new buffer)');
    WriteLn('  ctminterpreter :edit <file>       Open editor with file');
    WriteLn('  ctminterpreter pull               Fetch/update plugins from Codeberg');
    WriteLn('  ctminterpreter plugins            List all registered DSL plugins');
    WriteLn('');
    WriteLn('Built-in keywords:');
    WriteLn('  let / var <var> = <expr>          Assign variable');
    WriteLn('  print <expr>                      Print value');
    WriteLn('  pull / update                     Git-pull plugins repo');
    WriteLn('  if <expr> ... end                 Conditional block');
    WriteLn('  function name(p1,p2) { body }     Define a function');
    WriteLn('  return [expr]                     Return from a function');
    WriteLn('  throw expr                        Raise a catchable error');
    WriteLn('  try { } catch (e) { } [finally {}] Error handling');
    WriteLn('');
    WriteLn('Editor key bindings (when opened with :edit):');
    WriteLn('  Ctrl+S  Save    Ctrl+Q  Quit    Ctrl+Z  Undo');
    WriteLn('  Ctrl+F  Find    Ctrl+G  Go to line');
    WriteLn('  Ctrl+P  ctm pull inside editor   F1  Help');
    WriteLn('');
    WriteLn('Plugin namespaces:');
    WriteLn('  math.*   str.*   file.*   net.*   scheme.*');
    WriteLn('');
    WriteLn('Run with --plugins to see all plugin keywords.');
    PluginMgr.FinalizeAll;
    Halt(1);
  end;

  FileName := ParamStr(1);
  if not FileExists(FileName) then
  begin
    WriteLn('Error: file not found — ', FileName);
    PluginMgr.FinalizeAll;
    Halt(1);
  end;

  try
    GSource := TStringList.Create.Text;
    with TStringList.Create do
    try
      LoadFromFile(FileName);
      GSource := Text;
    finally
      Free;
    end;
    GPos := 1;
    Parse;
  except
    on E: Exception do
      WriteLn('Runtime error: ', E.Message);
  end;

  PluginMgr.FinalizeAll;
end.

