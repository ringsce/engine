unit SchemeVM;

{ ============================================================
  SchemeVM — Embedded R5RS-subset Scheme for CTMInterpreter
  ------------------------------------------------------------
  Features
  ~~~~~~~~
  • Full S-expression reader (numbers, strings, symbols,
    booleans, lists, dotted pairs, quote/quasiquote/unquote)
  • Tail-call optimised evaluator (iterative trampoline loop)
  • Special forms: quote if cond begin define set! lambda
                   let let* letrec and or do quasiquote
  • ~65 built-in procedures covering R5RS arithmetic, list
    operations, string utilities, I/O, and type predicates
  • No GC — VM owns all values and environments; freed on
    Destroy.  Suitable for script-length sessions.

  Integration with CTMInterpreter
  ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
  Include SchemeVM in the uses clause of schemeplugin.pas.
  The plugin wraps a TSchemeVM instance and bridges CTM
  variables ↔ Scheme global definitions via the public API.
  ============================================================ }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, Math;

const
  SCHEMEVM_VERSION = '1.0.0';

type
  ESchemeError = class(Exception);

  TSchemeVM  = class;
  TSchemeEnv = class;
  TSchemeVal = class;

  TSchemeKind = (
    skNum,      // floating-point number
    skStr,      // string literal
    skSym,      // symbol
    skBool,     // #t / #f
    skNil,      // '()
    skPair,     // cons cell
    skLambda,   // user closure
    skBuiltin,  // native procedure
    skVoid      // unspecified result (define / set! / for-each)
  );

  TBuiltinFn = function(Args: TSchemeVal): TSchemeVal of object;

  { ---- Unified value node ---- }
  TSchemeVal = class
  public
    Kind    : TSchemeKind;
    // skNum
    Num     : Double;
    // skStr | skSym | builtin name
    Str     : string;
    // skBool
    BVal    : Boolean;
    // skPair
    Car     : TSchemeVal;
    Cdr     : TSchemeVal;
    // skLambda
    Params  : TSchemeVal;   // param list (or single sym for vararg)
    Body    : TSchemeVal;   // list of body expressions
    LEnv    : TSchemeEnv;   // captured environment
    IsVA    : Boolean;      // single-symbol rest param?
    // skBuiltin
    Fn      : TBuiltinFn;

    function IsTrue: Boolean; inline;
    function ToDisplay: string;
    function ToWrite: string;
  end;

  TSchemeValArr = array of TSchemeVal;

  { ---- Environment frame ---- }
  TSchemeEnv = class
  private
    FVars  : TStringList;
    FParent: TSchemeEnv;
  public
    constructor Create(AParent: TSchemeEnv = nil);
    destructor  Destroy; override;
    procedure   Def(const N: string; V: TSchemeVal);
    function    Get(const N: string): TSchemeVal;   // raises if missing
    procedure   Mutate(const N: string; V: TSchemeVal); // set! semantics
    function    Has(const N: string): Boolean;
  end;

  { ---- The virtual machine ---- }
  TSchemeVM = class
  private
    FHeap  : TObjectList;   // owns all TSchemeVal
    FEnvs  : TObjectList;   // owns all TSchemeEnv (except FGlobal)
    FGlobal: TSchemeEnv;
    // singletons
    FTrue, FFalse, FNil, FVoid: TSchemeVal;

    { ---- allocators ---- }
    function Alloc: TSchemeVal;
    function NewEnv(Parent: TSchemeEnv): TSchemeEnv;

    function MkNum(N: Double): TSchemeVal;
    function MkStr(const S: string): TSchemeVal;
    function MkSym(const S: string): TSchemeVal;
    function MkBool(B: Boolean): TSchemeVal;
    function MkPair(A, D: TSchemeVal): TSchemeVal;
    function MkLambda(P, B: TSchemeVal; E: TSchemeEnv; VA: Boolean): TSchemeVal;
    function MkBuiltin(const N: string; F: TBuiltinFn): TSchemeVal;

    { ---- reader internals ---- }
    procedure RSkip(const S: string; var P: Integer);
    function  RStr(const S: string; var P: Integer): TSchemeVal;
    function  RAtom(const S: string; var P: Integer): TSchemeVal;
    function  RList(const S: string; var P: Integer): TSchemeVal;
    function  RExpr(const S: string; var P: Integer): TSchemeVal;

    { ---- evaluator helpers ---- }
    function  Car_(V: TSchemeVal): TSchemeVal;
    function  Cdr_(V: TSchemeVal): TSchemeVal;
    function  Cadr_(V: TSchemeVal): TSchemeVal;
    function  Caddr_(V: TSchemeVal): TSchemeVal;
    function  Cadddr_(V: TSchemeVal): TSchemeVal;
    function  LLen(V: TSchemeVal): Integer;
    function  L2Arr(V: TSchemeVal): TSchemeValArr;
    function  Arr2L(const A: TSchemeValArr): TSchemeVal;
    function  EvalArgs(ArgList: TSchemeVal; Env: TSchemeEnv): TSchemeVal;
    function  EvalQQ(Template: TSchemeVal; Env: TSchemeEnv): TSchemeVal;
    function  Append2(A, B: TSchemeVal): TSchemeVal;
    function  SEq(A, B: TSchemeVal): Boolean;     // eq? (identity/atom)
    function  SEqual(A, B: TSchemeVal): Boolean;  // equal? (deep)
    function  CheckN(Args: TSchemeVal; N: Integer;
                     const Name: string): TSchemeValArr;
    function  CheckMin(Args: TSchemeVal; N: Integer;
                     const Name: string): TSchemeValArr;
    function  NumArg(const A: TSchemeValArr; I: Integer;
                     const Name: string): Double;
    function  StrArg(const A: TSchemeValArr; I: Integer;
                     const Name: string): string;
    procedure Apply(Func, Args: TSchemeVal;
                    var Expr: TSchemeVal; var Env: TSchemeEnv);

    { ---- built-in procedure implementations ---- }
    // Arithmetic
    function bAdd(A: TSchemeVal): TSchemeVal;
    function bSub(A: TSchemeVal): TSchemeVal;
    function bMul(A: TSchemeVal): TSchemeVal;
    function bDiv(A: TSchemeVal): TSchemeVal;
    function bAbs(A: TSchemeVal): TSchemeVal;
    function bQuot(A: TSchemeVal): TSchemeVal;
    function bRem(A: TSchemeVal): TSchemeVal;
    function bMod(A: TSchemeVal): TSchemeVal;
    function bExpt(A: TSchemeVal): TSchemeVal;
    function bSqrt(A: TSchemeVal): TSchemeVal;
    function bFloor(A: TSchemeVal): TSchemeVal;
    function bCeil(A: TSchemeVal): TSchemeVal;
    function bTrunc(A: TSchemeVal): TSchemeVal;
    function bRound(A: TSchemeVal): TSchemeVal;
    function bMax(A: TSchemeVal): TSchemeVal;
    function bMin(A: TSchemeVal): TSchemeVal;
    function bGcd(A: TSchemeVal): TSchemeVal;
    function bLcm(A: TSchemeVal): TSchemeVal;
    // Comparison
    function bNumEq(A: TSchemeVal): TSchemeVal;
    function bLt(A: TSchemeVal): TSchemeVal;
    function bGt(A: TSchemeVal): TSchemeVal;
    function bLe(A: TSchemeVal): TSchemeVal;
    function bGe(A: TSchemeVal): TSchemeVal;
    // Boolean
    function bNot(A: TSchemeVal): TSchemeVal;
    // Pair / list
    function bCons(A: TSchemeVal): TSchemeVal;
    function bCar(A: TSchemeVal): TSchemeVal;
    function bCdr(A: TSchemeVal): TSchemeVal;
    function bCaar(A: TSchemeVal): TSchemeVal;
    function bCadr(A: TSchemeVal): TSchemeVal;
    function bCdar(A: TSchemeVal): TSchemeVal;
    function bCddr(A: TSchemeVal): TSchemeVal;
    function bList(A: TSchemeVal): TSchemeVal;
    function bLength(A: TSchemeVal): TSchemeVal;
    function bAppend(A: TSchemeVal): TSchemeVal;
    function bReverse(A: TSchemeVal): TSchemeVal;
    function bListTail(A: TSchemeVal): TSchemeVal;
    function bListRef(A: TSchemeVal): TSchemeVal;
    function bAssoc(A: TSchemeVal): TSchemeVal;
    function bAssq(A: TSchemeVal): TSchemeVal;
    function bMember(A: TSchemeVal): TSchemeVal;
    function bMemq(A: TSchemeVal): TSchemeVal;
    function bMap(A: TSchemeVal): TSchemeVal;
    function bForEach(A: TSchemeVal): TSchemeVal;
    function bApply(A: TSchemeVal): TSchemeVal;
    // String
    function bStrLen(A: TSchemeVal): TSchemeVal;
    function bStrAppend(A: TSchemeVal): TSchemeVal;
    function bSubstr(A: TSchemeVal): TSchemeVal;
    function bStr2Num(A: TSchemeVal): TSchemeVal;
    function bNum2Str(A: TSchemeVal): TSchemeVal;
    function bStr2Sym(A: TSchemeVal): TSchemeVal;
    function bSym2Str(A: TSchemeVal): TSchemeVal;
    function bStrEq(A: TSchemeVal): TSchemeVal;
    function bStrLt(A: TSchemeVal): TSchemeVal;
    function bStrGt(A: TSchemeVal): TSchemeVal;
    function bStrRef(A: TSchemeVal): TSchemeVal;
    function bStrUp(A: TSchemeVal): TSchemeVal;
    function bStrDn(A: TSchemeVal): TSchemeVal;
    function bMakeStr(A: TSchemeVal): TSchemeVal;
    // Type predicates
    function bIsNum(A: TSchemeVal): TSchemeVal;
    function bIsStr(A: TSchemeVal): TSchemeVal;
    function bIsSym(A: TSchemeVal): TSchemeVal;
    function bIsBool(A: TSchemeVal): TSchemeVal;
    function bIsNull(A: TSchemeVal): TSchemeVal;
    function bIsPair(A: TSchemeVal): TSchemeVal;
    function bIsProc(A: TSchemeVal): TSchemeVal;
    function bIsInt(A: TSchemeVal): TSchemeVal;
    function bIsZero(A: TSchemeVal): TSchemeVal;
    function bIsPos(A: TSchemeVal): TSchemeVal;
    function bIsNeg(A: TSchemeVal): TSchemeVal;
    function bIsEven(A: TSchemeVal): TSchemeVal;
    function bIsOdd(A: TSchemeVal): TSchemeVal;
    function bEq(A: TSchemeVal): TSchemeVal;
    function bEqual(A: TSchemeVal): TSchemeVal;
    // I/O
    function bDisplay(A: TSchemeVal): TSchemeVal;
    function bWrite(A: TSchemeVal): TSchemeVal;
    function bNewline(A: TSchemeVal): TSchemeVal;
    function bReadLine(A: TSchemeVal): TSchemeVal;
    function bError(A: TSchemeVal): TSchemeVal;
    // Misc
    function bVoid(A: TSchemeVal): TSchemeVal;
    function bE2I(A: TSchemeVal): TSchemeVal;   // exact->inexact
    function bI2E(A: TSchemeVal): TSchemeVal;   // inexact->exact

    procedure RegisterBuiltins;

  public
    constructor Create;
    destructor  Destroy; override;

    { ---- Core API ---- }
    function  Eval(Expr: TSchemeVal; Env: TSchemeEnv): TSchemeVal;
    function  EvalStr(const Source: string): TSchemeVal;
    function  LoadFile(const FileName: string): TSchemeVal;
    function  ReadOne(const Source: string): TSchemeVal;

    { ---- CTM bridge ---- }
    procedure Define(const Name: string; V: TSchemeVal);
    function  Lookup(const Name: string): TSchemeVal;
    function  MakeNum(N: Double): TSchemeVal;
    function  MakeStr(const S: string): TSchemeVal;
    function  MakeSym(const S: string): TSchemeVal;
    function  MakePair(A, D: TSchemeVal): TSchemeVal;
    function  MakeBool(B: Boolean): TSchemeVal;
    function  MakeList(const Items: array of TSchemeVal): TSchemeVal;
    function  ToDisplay(V: TSchemeVal): string;

    property  STrue : TSchemeVal read FTrue;
    property  SFalse: TSchemeVal read FFalse;
    property  SNil  : TSchemeVal read FNil;
    property  SVoid : TSchemeVal read FVoid;
    property  Global: TSchemeEnv read FGlobal;
  end;

implementation

{ ============================================================
  TSchemeVal
  ============================================================ }

function TSchemeVal.IsTrue: Boolean;
begin
  { Only #f is false in Scheme; everything else — including 0 — is true }
  Result := not ((Kind = skBool) and not BVal);
end;

function TSchemeVal.ToDisplay: string;
begin
  case Kind of
    skNum   : if Frac(Num) = 0 then Result := IntToStr(Trunc(Num))
              else Result := FloatToStr(Num);
    skStr   : Result := Str;
    skSym   : Result := Str;
    skBool  : if BVal then Result := '#t' else Result := '#f';
    skNil   : Result := '()';
    skVoid  : Result := '';
    skPair  :
    begin
      Result := '(';
      var V := Self;
      var First := True;
      while V.Kind = skPair do
      begin
        if not First then Result := Result + ' ';
        Result := Result + V.Car.ToDisplay;
        V := V.Cdr;
        First := False;
      end;
      if V.Kind <> skNil then
        Result := Result + ' . ' + V.ToDisplay;
      Result := Result + ')';
    end;
    skLambda : Result := '#<procedure>';
    skBuiltin: Result := '#<builtin:' + Str + '>';
    else       Result := '#<unknown>';
  end;
end;

function TSchemeVal.ToWrite: string;
begin
  if Kind = skStr then
    Result := '"' + StringReplace(StringReplace(Str, '\', '\\', [rfReplaceAll]),
                                  '"', '\"', [rfReplaceAll]) + '"'
  else if Kind = skPair then
  begin
    Result := '(';
    var V := Self;
    var First := True;
    while V.Kind = skPair do
    begin
      if not First then Result := Result + ' ';
      Result := Result + V.Car.ToWrite;
      V := V.Cdr;
      First := False;
    end;
    if V.Kind <> skNil then
      Result := Result + ' . ' + V.ToWrite;
    Result := Result + ')';
  end
  else
    Result := ToDisplay;
end;

{ ============================================================
  TSchemeEnv
  ============================================================ }

constructor TSchemeEnv.Create(AParent: TSchemeEnv);
begin
  inherited Create;
  FParent          := AParent;
  FVars            := TStringList.Create;
  FVars.Sorted     := True;
  FVars.Duplicates := dupError;
end;

destructor TSchemeEnv.Destroy;
begin
  FVars.Free;
  inherited;
end;

procedure TSchemeEnv.Def(const N: string; V: TSchemeVal);
var Idx: Integer;
begin
  Idx := FVars.IndexOf(N);
  if Idx >= 0 then
    FVars.Objects[Idx] := V
  else
    FVars.AddObject(N, V);
end;

function TSchemeEnv.Get(const N: string): TSchemeVal;
var
  Idx: Integer;
  E  : TSchemeEnv;
begin
  E := Self;
  while E <> nil do
  begin
    Idx := E.FVars.IndexOf(N);
    if Idx >= 0 then Exit(TSchemeVal(E.FVars.Objects[Idx]));
    E := E.FParent;
  end;
  raise ESchemeError.Create('Unbound variable: ' + N);
end;

procedure TSchemeEnv.Mutate(const N: string; V: TSchemeVal);
var
  Idx: Integer;
  E  : TSchemeEnv;
begin
  E := Self;
  while E <> nil do
  begin
    Idx := E.FVars.IndexOf(N);
    if Idx >= 0 then
    begin
      E.FVars.Objects[Idx] := V;
      Exit;
    end;
    E := E.FParent;
  end;
  raise ESchemeError.Create('set! on unbound variable: ' + N);
end;

function TSchemeEnv.Has(const N: string): Boolean;
begin
  Result := FVars.IndexOf(N) >= 0;
end;

{ ============================================================
  TSchemeVM — allocators
  ============================================================ }

function TSchemeVM.Alloc: TSchemeVal;
begin
  Result := TSchemeVal.Create;
  FHeap.Add(Result);
end;

function TSchemeVM.NewEnv(Parent: TSchemeEnv): TSchemeEnv;
begin
  Result := TSchemeEnv.Create(Parent);
  FEnvs.Add(Result);
end;

function TSchemeVM.MkNum(N: Double): TSchemeVal;
begin
  Result      := Alloc;
  Result.Kind := skNum;
  Result.Num  := N;
end;

function TSchemeVM.MkStr(const S: string): TSchemeVal;
begin
  Result      := Alloc;
  Result.Kind := skStr;
  Result.Str  := S;
end;

function TSchemeVM.MkSym(const S: string): TSchemeVal;
begin
  Result      := Alloc;
  Result.Kind := skSym;
  Result.Str  := S;
end;

function TSchemeVM.MkBool(B: Boolean): TSchemeVal;
begin
  if B then Result := FTrue else Result := FFalse;
end;

function TSchemeVM.MkPair(A, D: TSchemeVal): TSchemeVal;
begin
  Result      := Alloc;
  Result.Kind := skPair;
  Result.Car  := A;
  Result.Cdr  := D;
end;

function TSchemeVM.MkLambda(P, B: TSchemeVal; E: TSchemeEnv; VA: Boolean): TSchemeVal;
begin
  Result        := Alloc;
  Result.Kind   := skLambda;
  Result.Params := P;
  Result.Body   := B;
  Result.LEnv   := E;
  Result.IsVA   := VA;
end;

function TSchemeVM.MkBuiltin(const N: string; F: TBuiltinFn): TSchemeVal;
begin
  Result      := Alloc;
  Result.Kind := skBuiltin;
  Result.Str  := N;
  Result.Fn   := F;
end;

{ ============================================================
  Reader
  ============================================================ }

procedure TSchemeVM.RSkip(const S: string; var P: Integer);
begin
  while P <= Length(S) do
  begin
    if S[P] in [' ', #9, #10, #13] then
      Inc(P)
    else if S[P] = ';' then
    begin
      while (P <= Length(S)) and not (S[P] in [#10, #13]) do Inc(P);
    end
    else
      Break;
  end;
end;

function TSchemeVM.RStr(const S: string; var P: Integer): TSchemeVal;
var
  T: string;
begin
  Inc(P); { skip opening " }
  T := '';
  while (P <= Length(S)) and (S[P] <> '"') do
  begin
    if (S[P] = '\') and (P < Length(S)) then
    begin
      Inc(P);
      case S[P] of
        'n' : T := T + #10;
        't' : T := T + #9;
        'r' : T := T + #13;
        '"' : T := T + '"';
        '\' : T := T + '\';
        else  T := T + '\' + S[P];
      end;
    end
    else
      T := T + S[P];
    Inc(P);
  end;
  if P <= Length(S) then Inc(P); { skip closing " }
  Result := MkStr(T);
end;

function TSchemeVM.RAtom(const S: string; var P: Integer): TSchemeVal;
var
  T: string;
  N: Double;
begin
  T := '';
  while (P <= Length(S)) and
        not (S[P] in [' ', #9, #10, #13, '(', ')', '"', ';', '[', ']']) do
  begin
    T := T + S[P];
    Inc(P);
  end;

  if T = '#t' then Exit(FTrue);
  if T = '#f' then Exit(FFalse);
  if T = '#true'  then Exit(FTrue);
  if T = '#false' then Exit(FFalse);
  if T = '.' then
  begin
    Result := MkSym('.');
    Exit;
  end;

  { Try numeric }
  if TryStrToFloat(T, N) then
    Exit(MkNum(N));

  { Symbol (lowercase for case-insensitivity like R5RS) }
  Result := MkSym(LowerCase(T));
end;

function TSchemeVM.RList(const S: string; var P: Integer): TSchemeVal;
var
  Items : array of TSchemeVal;
  Count : Integer;
  V, Tail, DotCdr: TSchemeVal;
  I    : Integer;
  HasDot: Boolean;
begin
  Inc(P); { skip '(' or '[' }
  SetLength(Items, 0);
  Count  := 0;
  HasDot := False;
  DotCdr := nil;

  while True do
  begin
    RSkip(S, P);
    if P > Length(S) then
      raise ESchemeError.Create('Unterminated list');
    if (S[P] = ')') or (S[P] = ']') then
    begin
      Inc(P);
      Break;
    end;

    V := RExpr(S, P);

    { Dotted pair: detect '.' symbol }
    if (V.Kind = skSym) and (V.Str = '.') then
    begin
      HasDot := True;
      DotCdr := RExpr(S, P);
      RSkip(S, P);
      if (P <= Length(S)) and ((S[P] = ')') or (S[P] = ']')) then Inc(P);
      Break;
    end;

    SetLength(Items, Count + 1);
    Items[Count] := V;
    Inc(Count);
  end;

  { Build list right-to-left }
  if HasDot then
    Result := DotCdr
  else
    Result := FNil;

  for I := Count - 1 downto 0 do
    Result := MkPair(Items[I], Result);
end;

function TSchemeVM.RExpr(const S: string; var P: Integer): TSchemeVal;
var
  QSym: string;
begin
  RSkip(S, P);
  if P > Length(S) then Exit(nil);

  case S[P] of
    '(', '[': Result := RList(S, P);
    '"'     : Result := RStr(S, P);

    { Abbreviations }
    '''':
    begin
      Inc(P);
      QSym := 'quote';
      Result := MkPair(MkSym(QSym), MkPair(RExpr(S, P), FNil));
    end;
    '`':
    begin
      Inc(P);
      Result := MkPair(MkSym('quasiquote'), MkPair(RExpr(S, P), FNil));
    end;
    ',':
    begin
      Inc(P);
      if (P <= Length(S)) and (S[P] = '@') then
      begin
        Inc(P);
        Result := MkPair(MkSym('unquote-splicing'), MkPair(RExpr(S, P), FNil));
      end
      else
        Result := MkPair(MkSym('unquote'), MkPair(RExpr(S, P), FNil));
    end;

    else
      Result := RAtom(S, P);
  end;
end;

{ ============================================================
  Evaluator helpers
  ============================================================ }

function TSchemeVM.Car_(V: TSchemeVal): TSchemeVal;
begin
  if V.Kind <> skPair then raise ESchemeError.Create('car: not a pair');
  Result := V.Car;
end;

function TSchemeVM.Cdr_(V: TSchemeVal): TSchemeVal;
begin
  if V.Kind <> skPair then raise ESchemeError.Create('cdr: not a pair');
  Result := V.Cdr;
end;

function TSchemeVM.Cadr_(V: TSchemeVal): TSchemeVal;
begin Result := Car_(Cdr_(V)); end;

function TSchemeVM.Caddr_(V: TSchemeVal): TSchemeVal;
begin Result := Car_(Cdr_(Cdr_(V))); end;

function TSchemeVM.Cadddr_(V: TSchemeVal): TSchemeVal;
begin Result := Car_(Cdr_(Cdr_(Cdr_(V)))); end;

function TSchemeVM.LLen(V: TSchemeVal): Integer;
begin
  Result := 0;
  while V.Kind = skPair do
  begin
    Inc(Result);
    V := V.Cdr;
  end;
end;

function TSchemeVM.L2Arr(V: TSchemeVal): TSchemeValArr;
var I: Integer;
begin
  SetLength(Result, LLen(V));
  I := 0;
  while V.Kind = skPair do
  begin
    Result[I] := V.Car;
    V := V.Cdr;
    Inc(I);
  end;
end;

function TSchemeVM.Arr2L(const A: TSchemeValArr): TSchemeVal;
var I: Integer;
begin
  Result := FNil;
  for I := High(A) downto 0 do
    Result := MkPair(A[I], Result);
end;

function TSchemeVM.EvalArgs(ArgList: TSchemeVal; Env: TSchemeEnv): TSchemeVal;
var
  Head, Tail, Node: TSchemeVal;
begin
  if ArgList.Kind = skNil then Exit(FNil);
  Head := MkPair(Eval(ArgList.Car, Env), FNil);
  Tail := Head;
  ArgList := ArgList.Cdr;
  while ArgList.Kind = skPair do
  begin
    Node := MkPair(Eval(ArgList.Car, Env), FNil);
    Tail.Cdr := Node;
    Tail := Node;
    ArgList := ArgList.Cdr;
  end;
  Result := Head;
end;

function TSchemeVM.EvalQQ(Template: TSchemeVal; Env: TSchemeEnv): TSchemeVal;
var
  A, B: TSchemeVal;
  Arr : TSchemeValArr;
  I   : Integer;
  Res : TSchemeVal;
begin
  if Template.Kind = skPair then
  begin
    { (unquote expr) → eval expr }
    if (Template.Car.Kind = skSym) and (Template.Car.Str = 'unquote') then
      Exit(Eval(Cadr_(Template), Env));

    { Build list element-by-element, handling unquote-splicing }
    Res := FNil;
    var Parts: array of TSchemeVal;
    SetLength(Parts, 0);
    var V := Template;

    while V.Kind = skPair do
    begin
      if (V.Car.Kind = skPair) and
         (V.Car.Car.Kind = skSym) and
         (V.Car.Car.Str = 'unquote-splicing') then
      begin
        { splice: evaluate and append the list }
        A := Eval(Cadr_(V.Car), Env);
        Arr := L2Arr(A);
        for I := 0 to High(Arr) do
        begin
          SetLength(Parts, Length(Parts) + 1);
          Parts[High(Parts)] := Arr[I];
        end;
      end
      else
      begin
        SetLength(Parts, Length(Parts) + 1);
        Parts[High(Parts)] := EvalQQ(V.Car, Env);
      end;
      V := V.Cdr;
    end;
    { Handle dotted tail }
    if V.Kind <> skNil then
      Result := EvalQQ(V, Env)
    else
      Result := FNil;
    for I := High(Parts) downto 0 do
      Result := MkPair(Parts[I], Result);
  end
  else if (Template.Kind = skSym) then
    { Symbols in quasiquote are kept as-is (quoted) unless unquoted }
    Result := Template
  else
    Result := Template;
end;

function TSchemeVM.Append2(A, B: TSchemeVal): TSchemeVal;
var Parts: TSchemeValArr;
    I    : Integer;
begin
  Parts := L2Arr(A);
  Result := B;
  for I := High(Parts) downto 0 do
    Result := MkPair(Parts[I], Result);
end;

function TSchemeVM.SEq(A, B: TSchemeVal): Boolean;
begin
  if A = B then Exit(True);
  if A.Kind <> B.Kind then Exit(False);
  case A.Kind of
    skNum  : Result := A.Num = B.Num;
    skStr,
    skSym  : Result := A.Str = B.Str;
    skBool : Result := A.BVal = B.BVal;
    skNil  : Result := True;
    else     Result := A = B;
  end;
end;

function TSchemeVM.SEqual(A, B: TSchemeVal): Boolean;
begin
  if SEq(A, B) then Exit(True);
  if A.Kind <> B.Kind then Exit(False);
  if A.Kind = skPair then
    Result := SEqual(A.Car, B.Car) and SEqual(A.Cdr, B.Cdr)
  else
    Result := False;
end;

function TSchemeVM.CheckN(Args: TSchemeVal; N: Integer;
                          const Name: string): TSchemeValArr;
begin
  Result := L2Arr(Args);
  if Length(Result) <> N then
    raise ESchemeError.CreateFmt('%s: expects %d argument(s), got %d',
          [Name, N, Length(Result)]);
end;

function TSchemeVM.CheckMin(Args: TSchemeVal; N: Integer;
                            const Name: string): TSchemeValArr;
begin
  Result := L2Arr(Args);
  if Length(Result) < N then
    raise ESchemeError.CreateFmt('%s: expects at least %d argument(s), got %d',
          [Name, N, Length(Result)]);
end;

function TSchemeVM.NumArg(const A: TSchemeValArr; I: Integer;
                          const Name: string): Double;
begin
  if A[I].Kind <> skNum then
    raise ESchemeError.CreateFmt('%s: argument %d must be a number', [Name, I+1]);
  Result := A[I].Num;
end;

function TSchemeVM.StrArg(const A: TSchemeValArr; I: Integer;
                          const Name: string): string;
begin
  if A[I].Kind <> skStr then
    raise ESchemeError.CreateFmt('%s: argument %d must be a string', [Name, I+1]);
  Result := A[I].Str;
end;

{ Apply a procedure: sets Expr/Env for TCO or returns directly for builtins }
procedure TSchemeVM.Apply(Func, Args: TSchemeVal;
                          var Expr: TSchemeVal; var Env: TSchemeEnv);
var
  CallEnv: TSchemeEnv;
  Param, Body, Rest: TSchemeVal;
begin
  if Func.Kind = skBuiltin then
  begin
    Expr := Func.Fn(Args);
    Env  := nil; { signals: result is ready, stop TCO loop }
    Exit;
  end;

  if Func.Kind = skLambda then
  begin
    CallEnv := NewEnv(Func.LEnv);

    if Func.IsVA then
      { (lambda args body) — single symbol binds whole arg list }
      CallEnv.Def(Func.Params.Str, Args)
    else
    begin
      Param := Func.Params;
      Rest  := Args;
      while Param.Kind = skPair do
      begin
        if Rest.Kind = skNil then
          raise ESchemeError.Create('Too few arguments to lambda');
        CallEnv.Def(Param.Car.Str, Rest.Car);
        Param := Param.Cdr;
        Rest  := Rest.Cdr;
      end;
      { Dotted rest param: (lambda (a b . rest) ...) }
      if Param.Kind = skSym then
        CallEnv.Def(Param.Str, Rest)
      else if Rest.Kind <> skNil then
        raise ESchemeError.Create('Too many arguments to lambda');
    end;

    { Eval all body forms except last — then tail-call the last }
    Body := Func.Body;
    while Body.Cdr.Kind <> skNil do
    begin
      Eval(Body.Car, CallEnv);
      Body := Body.Cdr;
    end;
    Expr := Body.Car;
    Env  := CallEnv;
    { TCO: caller will continue the loop }
  end
  else
    raise ESchemeError.Create('Not a procedure: ' + Func.ToDisplay);
end;

{ ============================================================
  Main evaluator — iterative trampoline with TCO
  ============================================================ }
function TSchemeVM.Eval(Expr: TSchemeVal; Env: TSchemeEnv): TSchemeVal;
var
  S   : string;
  V, Func, Args, Body, Param, Cond_: TSchemeVal;
  CallEnv: TSchemeEnv;
  A   : TSchemeValArr;
  I   : Integer;
label again;
begin
  again:

  if Expr = nil then Exit(FVoid);

  case Expr.Kind of

    { Self-evaluating }
    skNum, skStr, skBool, skNil, skVoid:
      Exit(Expr);

    { Variable lookup }
    skSym:
      Exit(Env.Get(Expr.Str));

    { Pair = application or special form }
    skPair:
    begin
      if Expr.Car.Kind = skSym then
      begin
        S := Expr.Car.Str;

        { ---- Special forms ---- }

        if S = 'quote' then
          Exit(Cadr_(Expr));

        if S = 'if' then
        begin
          V := Eval(Cadr_(Expr), Env);
          if V.IsTrue then
            Expr := Caddr_(Expr)
          else if LLen(Expr) > 3 then
            Expr := Cadddr_(Expr)
          else
            Exit(FVoid);
          goto again;
        end;

        if S = 'begin' then
        begin
          Body := Expr.Cdr;
          if Body.Kind = skNil then Exit(FVoid);
          while Body.Cdr.Kind <> skNil do
          begin
            Eval(Body.Car, Env);
            Body := Body.Cdr;
          end;
          Expr := Body.Car;
          goto again;
        end;

        if S = 'define' then
        begin
          if Cadr_(Expr).Kind = skSym then
          begin
            { (define var expr) }
            V := Eval(Caddr_(Expr), Env);
            Env.Def(Cadr_(Expr).Str, V);
          end
          else
          begin
            { (define (f p1 p2) body...) → sugar }
            Param := Cadr_(Expr);          // (f p1 p2)
            V := MkLambda(Param.Cdr,       // (p1 p2)
                          Expr.Cdr.Cdr,    // (body...)
                          Env, False);
            Env.Def(Param.Car.Str, V);
          end;
          Exit(FVoid);
        end;

        if S = 'set!' then
        begin
          V := Eval(Caddr_(Expr), Env);
          Env.Mutate(Cadr_(Expr).Str, V);
          Exit(FVoid);
        end;

        if S = 'lambda' then
        begin
          Param := Cadr_(Expr);
          Body  := Expr.Cdr.Cdr;
          { (lambda args body) — vararg if Param is a symbol }
          Exit(MkLambda(Param, Body, Env, Param.Kind = skSym));
        end;

        if S = 'let' then
        begin
          { named let: (let loop ((v e) ...) body) }
          if Cadr_(Expr).Kind = skSym then
          begin
            var LoopName := Cadr_(Expr).Str;
            var Bindings := Caddr_(Expr);
            Body  := Expr.Cdr.Cdr.Cdr;
            CallEnv := NewEnv(Env);
            Param := Bindings;
            var ParamList := FNil;
            var ArgList   := FNil;
            var PArr: TSchemeValArr;
            SetLength(PArr, 0);
            var AArr: TSchemeValArr;
            SetLength(AArr, 0);
            while Param.Kind = skPair do
            begin
              SetLength(PArr, Length(PArr)+1);
              PArr[High(PArr)] := MkSym(Param.Car.Car.Str);
              SetLength(AArr, Length(AArr)+1);
              AArr[High(AArr)] := Eval(Param.Car.Cdr.Car, Env);
              Param := Param.Cdr;
            end;
            ParamList := Arr2L(PArr);
            var LoopLambda := MkLambda(ParamList, Body, CallEnv, False);
            CallEnv.Def(LoopName, LoopLambda);
            for I := 0 to High(PArr) do
              CallEnv.Def(PArr[I].Str, AArr[I]);
            Expr := Body.Car;  { TCO into the body }
            while Body.Cdr.Kind <> skNil do
            begin
              Eval(Body.Car, CallEnv);
              Body := Body.Cdr;
            end;
            Expr := Body.Car;
            Env  := CallEnv;
            goto again;
          end;

          { normal let }
          CallEnv := NewEnv(Env);
          Param := Cadr_(Expr);
          while Param.Kind = skPair do
          begin
            CallEnv.Def(Param.Car.Car.Str,
                        Eval(Param.Car.Cdr.Car, Env));
            Param := Param.Cdr;
          end;
          Body := Expr.Cdr.Cdr;
          while Body.Cdr.Kind <> skNil do
          begin
            Eval(Body.Car, CallEnv);
            Body := Body.Cdr;
          end;
          Expr := Body.Car;
          Env  := CallEnv;
          goto again;
        end;

        if S = 'let*' then
        begin
          CallEnv := NewEnv(Env);
          Param := Cadr_(Expr);
          while Param.Kind = skPair do
          begin
            CallEnv.Def(Param.Car.Car.Str,
                        Eval(Param.Car.Cdr.Car, CallEnv));
            Param := Param.Cdr;
          end;
          Body := Expr.Cdr.Cdr;
          while Body.Cdr.Kind <> skNil do
          begin
            Eval(Body.Car, CallEnv);
            Body := Body.Cdr;
          end;
          Expr := Body.Car;
          Env  := CallEnv;
          goto again;
        end;

        if S = 'letrec' then
        begin
          CallEnv := NewEnv(Env);
          Param := Cadr_(Expr);
          while Param.Kind = skPair do  { forward declare }
          begin
            CallEnv.Def(Param.Car.Car.Str, FVoid);
            Param := Param.Cdr;
          end;
          Param := Cadr_(Expr);
          while Param.Kind = skPair do  { then mutate }
          begin
            CallEnv.Mutate(Param.Car.Car.Str,
                           Eval(Param.Car.Cdr.Car, CallEnv));
            Param := Param.Cdr;
          end;
          Body := Expr.Cdr.Cdr;
          while Body.Cdr.Kind <> skNil do
          begin
            Eval(Body.Car, CallEnv);
            Body := Body.Cdr;
          end;
          Expr := Body.Car;
          Env  := CallEnv;
          goto again;
        end;

        if S = 'and' then
        begin
          Param := Expr.Cdr;
          if Param.Kind = skNil then Exit(FTrue);
          while Param.Cdr.Kind <> skNil do
          begin
            if not Eval(Param.Car, Env).IsTrue then Exit(FFalse);
            Param := Param.Cdr;
          end;
          Expr := Param.Car;
          goto again;
        end;

        if S = 'or' then
        begin
          Param := Expr.Cdr;
          if Param.Kind = skNil then Exit(FFalse);
          while Param.Cdr.Kind <> skNil do
          begin
            V := Eval(Param.Car, Env);
            if V.IsTrue then Exit(V);
            Param := Param.Cdr;
          end;
          Expr := Param.Car;
          goto again;
        end;

        if S = 'cond' then
        begin
          Param := Expr.Cdr;
          while Param.Kind = skPair do
          begin
            Cond_ := Param.Car;
            if (Cond_.Car.Kind = skSym) and (Cond_.Car.Str = 'else') then
            begin
              Body := Cond_.Cdr;
              while Body.Cdr.Kind <> skNil do
              begin
                Eval(Body.Car, Env);
                Body := Body.Cdr;
              end;
              Expr := Body.Car;
              goto again;
            end;
            V := Eval(Cond_.Car, Env);
            if V.IsTrue then
            begin
              if Cond_.Cdr.Kind = skNil then Exit(V);
              Body := Cond_.Cdr;
              while Body.Cdr.Kind <> skNil do
              begin
                Eval(Body.Car, Env);
                Body := Body.Cdr;
              end;
              Expr := Body.Car;
              goto again;
            end;
            Param := Param.Cdr;
          end;
          Exit(FVoid);
        end;

        if S = 'when' then
        begin
          if Eval(Cadr_(Expr), Env).IsTrue then
          begin
            Body := Expr.Cdr.Cdr;
            while Body.Cdr.Kind <> skNil do
            begin
              Eval(Body.Car, Env);
              Body := Body.Cdr;
            end;
            Expr := Body.Car;
            goto again;
          end;
          Exit(FVoid);
        end;

        if S = 'unless' then
        begin
          if not Eval(Cadr_(Expr), Env).IsTrue then
          begin
            Body := Expr.Cdr.Cdr;
            while Body.Cdr.Kind <> skNil do
            begin
              Eval(Body.Car, Env);
              Body := Body.Cdr;
            end;
            Expr := Body.Car;
            goto again;
          end;
          Exit(FVoid);
        end;

        if S = 'quasiquote' then
          Exit(EvalQQ(Cadr_(Expr), Env));

        if S = 'do' then
        begin
          { (do ((var init step) ...) (test result...) body...) }
          var VarSpecs := Cadr_(Expr);
          var TestExpr := Caddr_(Expr);
          Body := Expr.Cdr.Cdr.Cdr;
          CallEnv := NewEnv(Env);
          var VarList := VarSpecs;
          while VarList.Kind = skPair do
          begin
            CallEnv.Def(VarList.Car.Car.Str,
                        Eval(VarList.Car.Cdr.Car, Env));
            VarList := VarList.Cdr;
          end;
          while not Eval(TestExpr.Car, CallEnv).IsTrue do
          begin
            { Execute body }
            var BodyV := Body;
            while BodyV.Kind = skPair do
            begin
              Eval(BodyV.Car, CallEnv);
              BodyV := BodyV.Cdr;
            end;
            { Step all variables simultaneously }
            var Steps: TSchemeValArr;
            SetLength(Steps, 0);
            var VNames: TStringDynArray;
            SetLength(VNames, 0);
            VarList := VarSpecs;
            while VarList.Kind = skPair do
            begin
              if VarList.Car.Cdr.Cdr.Kind = skPair then
              begin
                SetLength(Steps, Length(Steps)+1);
                Steps[High(Steps)] := Eval(VarList.Car.Cdr.Cdr.Car, CallEnv);
                SetLength(VNames, Length(VNames)+1);
                VNames[High(VNames)] := VarList.Car.Car.Str;
              end;
              VarList := VarList.Cdr;
            end;
            for I := 0 to High(Steps) do
              CallEnv.Mutate(VNames[I], Steps[I]);
          end;
          { Test true: evaluate result expressions }
          var ResultE := TestExpr.Cdr;
          if ResultE.Kind = skNil then Exit(FVoid);
          while ResultE.Cdr.Kind <> skNil do
          begin
            Eval(ResultE.Car, CallEnv);
            ResultE := ResultE.Cdr;
          end;
          Expr := ResultE.Car;
          Env  := CallEnv;
          goto again;
        end;

      end; { S = symbol special form check }

      { ---- Procedure application ---- }
      Func := Eval(Expr.Car, Env);
      Args := EvalArgs(Expr.Cdr, Env);
      Apply(Func, Args, Expr, Env);
      if Env = nil then Exit(Expr);   { builtin returned directly }
      goto again;                     { tail-call loop }
    end;

    else
      Exit(Expr);   { skLambda/skBuiltin are self-evaluating when met raw }
  end;

  Result := FVoid;
end;

{ ============================================================
  Built-in procedures
  ============================================================ }

function TSchemeVM.bAdd(A: TSchemeVal): TSchemeVal;
var S: Double; V: TSchemeVal;
begin
  S := 0;
  V := A;
  while V.Kind = skPair do
  begin
    if V.Car.Kind <> skNum then
      raise ESchemeError.Create('+: not a number: ' + V.Car.ToDisplay);
    S := S + V.Car.Num;
    V := V.Cdr;
  end;
  Result := MkNum(S);
end;

function TSchemeVM.bSub(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr; I: Integer; S: Double;
begin
  Arr := CheckMin(A, 1, '-');
  if Length(Arr) = 1 then Exit(MkNum(-NumArg(Arr, 0, '-')));
  S := NumArg(Arr, 0, '-');
  for I := 1 to High(Arr) do S := S - NumArg(Arr, I, '-');
  Result := MkNum(S);
end;

function TSchemeVM.bMul(A: TSchemeVal): TSchemeVal;
var S: Double; V: TSchemeVal;
begin
  S := 1;
  V := A;
  while V.Kind = skPair do
  begin
    if V.Car.Kind <> skNum then
      raise ESchemeError.Create('*: not a number');
    S := S * V.Car.Num;
    V := V.Cdr;
  end;
  Result := MkNum(S);
end;

function TSchemeVM.bDiv(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr; I: Integer; S: Double;
begin
  Arr := CheckMin(A, 1, '/');
  if Length(Arr) = 1 then Exit(MkNum(1.0 / NumArg(Arr, 0, '/')));
  S := NumArg(Arr, 0, '/');
  for I := 1 to High(Arr) do
  begin
    if NumArg(Arr, I, '/') = 0 then raise ESchemeError.Create('/: division by zero');
    S := S / NumArg(Arr, I, '/');
  end;
  Result := MkNum(S);
end;

function TSchemeVM.bAbs(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr;
begin Arr := CheckN(A, 1, 'abs'); Result := MkNum(Abs(NumArg(Arr,0,'abs'))); end;

function TSchemeVM.bQuot(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr;
begin
  Arr := CheckN(A, 2, 'quotient');
  Result := MkNum(Trunc(NumArg(Arr,0,'quotient') / NumArg(Arr,1,'quotient')));
end;

function TSchemeVM.bRem(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr; X, Y: Double;
begin
  Arr := CheckN(A, 2, 'remainder');
  X := NumArg(Arr,0,'remainder'); Y := NumArg(Arr,1,'remainder');
  Result := MkNum(X - Trunc(X/Y)*Y);
end;

function TSchemeVM.bMod(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr; X, Y, R: Double;
begin
  Arr := CheckN(A, 2, 'modulo');
  X := NumArg(Arr,0,'modulo'); Y := NumArg(Arr,1,'modulo');
  R := X - Floor(X/Y)*Y;
  Result := MkNum(R);
end;

function TSchemeVM.bExpt(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr;
begin Arr := CheckN(A,2,'expt'); Result := MkNum(Power(NumArg(Arr,0,'expt'),NumArg(Arr,1,'expt'))); end;

function TSchemeVM.bSqrt(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr;
begin Arr := CheckN(A,1,'sqrt'); Result := MkNum(Sqrt(NumArg(Arr,0,'sqrt'))); end;

function TSchemeVM.bFloor(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr;
begin Arr := CheckN(A,1,'floor'); Result := MkNum(Floor(NumArg(Arr,0,'floor'))); end;

function TSchemeVM.bCeil(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr;
begin Arr := CheckN(A,1,'ceiling'); Result := MkNum(Ceil(NumArg(Arr,0,'ceiling'))); end;

function TSchemeVM.bTrunc(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr;
begin Arr := CheckN(A,1,'truncate'); Result := MkNum(Trunc(NumArg(Arr,0,'truncate'))); end;

function TSchemeVM.bRound(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr; N: Double; I: Int64;
begin
  Arr := CheckN(A,1,'round'); N := NumArg(Arr,0,'round');
  I := Round(N);
  { Banker's rounding: round half to even }
  if Abs(N - Trunc(N)) = 0.5 then
    if Odd(Abs(Trunc(N))) then I := Trunc(N) + Sign(N) else I := Trunc(N);
  Result := MkNum(I);
end;

function TSchemeVM.bMax(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr; M: Double; I: Integer;
begin
  Arr := CheckMin(A, 1, 'max'); M := NumArg(Arr,0,'max');
  for I := 1 to High(Arr) do if NumArg(Arr,I,'max') > M then M := Arr[I].Num;
  Result := MkNum(M);
end;

function TSchemeVM.bMin(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr; M: Double; I: Integer;
begin
  Arr := CheckMin(A, 1, 'min'); M := NumArg(Arr,0,'min');
  for I := 1 to High(Arr) do if NumArg(Arr,I,'min') < M then M := Arr[I].Num;
  Result := MkNum(M);
end;

function TSchemeVM.bGcd(A: TSchemeVal): TSchemeVal;
  function gcd2(X, Y: Int64): Int64;
  begin while Y <> 0 do begin var T := Y; Y := X mod Y; X := T; end; Result := Abs(X); end;
var Arr: TSchemeValArr; G: Int64; I: Integer;
begin
  Arr := L2Arr(A); if Length(Arr) = 0 then Exit(MkNum(0));
  G := Abs(Round(Arr[0].Num));
  for I := 1 to High(Arr) do G := gcd2(G, Abs(Round(Arr[I].Num)));
  Result := MkNum(G);
end;

function TSchemeVM.bLcm(A: TSchemeVal): TSchemeVal;
  function gcd2(X, Y: Int64): Int64;
  begin while Y <> 0 do begin var T := Y; Y := X mod Y; X := T; end; Result := Abs(X); end;
var Arr: TSchemeValArr; L: Int64; I: Integer;
begin
  Arr := L2Arr(A); if Length(Arr) = 0 then Exit(MkNum(1));
  L := Abs(Round(Arr[0].Num));
  for I := 1 to High(Arr) do
  begin
    var Y := Abs(Round(Arr[I].Num));
    if (L = 0) or (Y = 0) then L := 0 else L := (L div gcd2(L, Y)) * Y;
  end;
  Result := MkNum(L);
end;

{ Comparison helpers — accept variadic chain like (< 1 2 3) }
function TSchemeVM.bNumEq(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr; I: Integer;
begin
  Arr := CheckMin(A,2,'=');
  for I := 0 to High(Arr)-1 do
    if NumArg(Arr,I,'=') <> NumArg(Arr,I+1,'=') then Exit(FFalse);
  Result := FTrue;
end;

function TSchemeVM.bLt(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr; I: Integer;
begin
  Arr := CheckMin(A,2,'<');
  for I := 0 to High(Arr)-1 do
    if not (NumArg(Arr,I,'<') < NumArg(Arr,I+1,'<')) then Exit(FFalse);
  Result := FTrue;
end;

function TSchemeVM.bGt(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr; I: Integer;
begin
  Arr := CheckMin(A,2,'>');
  for I := 0 to High(Arr)-1 do
    if not (NumArg(Arr,I,'>') > NumArg(Arr,I+1,'>')) then Exit(FFalse);
  Result := FTrue;
end;

function TSchemeVM.bLe(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr; I: Integer;
begin
  Arr := CheckMin(A,2,'<=');
  for I := 0 to High(Arr)-1 do
    if not (NumArg(Arr,I,'<=') <= NumArg(Arr,I+1,'<=')) then Exit(FFalse);
  Result := FTrue;
end;

function TSchemeVM.bGe(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr; I: Integer;
begin
  Arr := CheckMin(A,2,'>=');
  for I := 0 to High(Arr)-1 do
    if not (NumArg(Arr,I,'>=') >= NumArg(Arr,I+1,'>=')) then Exit(FFalse);
  Result := FTrue;
end;

function TSchemeVM.bNot(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr;
begin Arr := CheckN(A,1,'not'); Result := MkBool(not Arr[0].IsTrue); end;

{ Pair ops }
function TSchemeVM.bCons(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr;
begin Arr := CheckN(A,2,'cons'); Result := MkPair(Arr[0],Arr[1]); end;

function TSchemeVM.bCar(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr;
begin Arr := CheckN(A,1,'car'); Result := Car_(Arr[0]); end;

function TSchemeVM.bCdr(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr;
begin Arr := CheckN(A,1,'cdr'); Result := Cdr_(Arr[0]); end;

function TSchemeVM.bCaar(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr;
begin Arr := CheckN(A,1,'caar'); Result := Car_(Car_(Arr[0])); end;

function TSchemeVM.bCadr(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr;
begin Arr := CheckN(A,1,'cadr'); Result := Car_(Cdr_(Arr[0])); end;

function TSchemeVM.bCdar(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr;
begin Arr := CheckN(A,1,'cdar'); Result := Cdr_(Car_(Arr[0])); end;

function TSchemeVM.bCddr(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr;
begin Arr := CheckN(A,1,'cddr'); Result := Cdr_(Cdr_(Arr[0])); end;

function TSchemeVM.bList(A: TSchemeVal): TSchemeVal;
begin Result := A; end;  { args already a list }

function TSchemeVM.bLength(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr;
begin Arr := CheckN(A,1,'length'); Result := MkNum(LLen(Arr[0])); end;

function TSchemeVM.bAppend(A: TSchemeVal): TSchemeVal;
var V: TSchemeVal;
begin
  if A.Kind = skNil then Exit(FNil);
  V := A;
  Result := FNil;
  while V.Cdr.Kind <> skNil do
  begin
    Result := Append2(V.Car, bAppend(V.Cdr));
    Exit;
  end;
  Result := V.Car;
end;

function TSchemeVM.bReverse(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr; I: Integer;
begin
  Arr := CheckN(A,1,'reverse');
  Result := FNil;
  var V := Arr[0];
  while V.Kind = skPair do
  begin
    Result := MkPair(V.Car, Result);
    V := V.Cdr;
  end;
end;

function TSchemeVM.bListTail(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr; I, N: Integer;
begin
  Arr := CheckN(A,2,'list-tail');
  N := Round(NumArg(Arr,1,'list-tail'));
  Result := Arr[0];
  for I := 1 to N do
  begin
    if Result.Kind <> skPair then
      raise ESchemeError.Create('list-tail: index out of range');
    Result := Result.Cdr;
  end;
end;

function TSchemeVM.bListRef(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr;
begin
  Arr := CheckN(A,2,'list-ref');
  Result := Car_(bListTail(A));
end;

function TSchemeVM.bAssoc(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr; V: TSchemeVal;
begin
  Arr := CheckN(A,2,'assoc'); V := Arr[1];
  while V.Kind = skPair do
  begin
    if SEqual(V.Car.Car, Arr[0]) then Exit(V.Car);
    V := V.Cdr;
  end;
  Result := FFalse;
end;

function TSchemeVM.bAssq(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr; V: TSchemeVal;
begin
  Arr := CheckN(A,2,'assq'); V := Arr[1];
  while V.Kind = skPair do
  begin
    if SEq(V.Car.Car, Arr[0]) then Exit(V.Car);
    V := V.Cdr;
  end;
  Result := FFalse;
end;

function TSchemeVM.bMember(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr; V: TSchemeVal;
begin
  Arr := CheckN(A,2,'member'); V := Arr[1];
  while V.Kind = skPair do
  begin
    if SEqual(V.Car, Arr[0]) then Exit(V);
    V := V.Cdr;
  end;
  Result := FFalse;
end;

function TSchemeVM.bMemq(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr; V: TSchemeVal;
begin
  Arr := CheckN(A,2,'memq'); V := Arr[1];
  while V.Kind = skPair do
  begin
    if SEq(V.Car, Arr[0]) then Exit(V);
    V := V.Cdr;
  end;
  Result := FFalse;
end;

function TSchemeVM.bMap(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr; V, Head, Tail, Node, CallArgs, Func_: TSchemeVal;
    InLists: array of TSchemeVal;
    Done: Boolean;
    I: Integer;
    E: TSchemeEnv;
    Dummy: TSchemeVal;
begin
  Arr := CheckMin(A,2,'map');
  Func_ := Arr[0];
  SetLength(InLists, Length(Arr)-1);
  for I := 0 to High(InLists) do InLists[I] := Arr[I+1];
  Head := FNil; Tail := FNil;
  while True do
  begin
    Done := InLists[0].Kind = skNil;
    if Done then Break;
    CallArgs := FNil;
    for I := High(InLists) downto 0 do
      CallArgs := MkPair(InLists[I].Car, CallArgs);
    for I := 0 to High(InLists) do InLists[I] := InLists[I].Cdr;
    E := FGlobal;
    Apply(Func_, CallArgs, Dummy, E);
    var MapRes: TSchemeVal;
    if E = nil then MapRes := Dummy else MapRes := Eval(Dummy, E);
    Node := MkPair(MapRes, FNil);
    if Head.Kind = skNil then begin Head := Node; Tail := Node; end
    else begin Tail.Cdr := Node; Tail := Node; end;
  end;
  Result := Head;
end;

function TSchemeVM.bForEach(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr; InLists: array of TSchemeVal;
    CallArgs, Func_, Dummy: TSchemeVal;
    E: TSchemeEnv;
    I: Integer;
begin
  Arr := CheckMin(A,2,'for-each');
  Func_ := Arr[0];
  SetLength(InLists, Length(Arr)-1);
  for I := 0 to High(InLists) do InLists[I] := Arr[I+1];
  while InLists[0].Kind = skPair do
  begin
    CallArgs := FNil;
    for I := High(InLists) downto 0 do
      CallArgs := MkPair(InLists[I].Car, CallArgs);
    for I := 0 to High(InLists) do InLists[I] := InLists[I].Cdr;
    E := FGlobal;
    Apply(Func_, CallArgs, Dummy, E);
    if E <> nil then Eval(Dummy, E);
  end;
  Result := FVoid;
end;

function TSchemeVM.bApply(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr; Func_, Args, Head, Cur: TSchemeVal;
    E: TSchemeEnv;
    I: Integer;
begin
  Arr := CheckMin(A,2,'apply');
  Func_ := Arr[0];
  { All middle args become a list; last arg is already a list }
  Args := Arr[High(Arr)];
  for I := High(Arr)-1 downto 1 do
    Args := MkPair(Arr[I], Args);
  E := FGlobal;
  Apply(Func_, Args, Head, E);
  if E = nil then Exit(Head);
  Result := Eval(Head, E);
end;

{ String builtins }
function TSchemeVM.bStrLen(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr;
begin Arr := CheckN(A,1,'string-length'); Result := MkNum(Length(StrArg(Arr,0,'string-length'))); end;

function TSchemeVM.bStrAppend(A: TSchemeVal): TSchemeVal;
var T: string; V: TSchemeVal;
begin
  T := ''; V := A;
  while V.Kind = skPair do
  begin
    if V.Car.Kind <> skStr then
      raise ESchemeError.Create('string-append: not a string');
    T := T + V.Car.Str; V := V.Cdr;
  end;
  Result := MkStr(T);
end;

function TSchemeVM.bSubstr(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr; S: string; Start, Len_: Integer;
begin
  Arr := CheckMin(A,2,'substring');
  S := StrArg(Arr,0,'substring');
  Start := Round(NumArg(Arr,1,'substring'));
  if Length(Arr) > 2 then
    Len_ := Round(NumArg(Arr,2,'substring')) - Start
  else
    Len_ := Length(S) - Start;
  Result := MkStr(Copy(S, Start+1, Len_));
end;

function TSchemeVM.bStr2Num(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr; N: Double;
begin
  Arr := CheckN(A,1,'string->number');
  if TryStrToFloat(Arr[0].Str, N) then Result := MkNum(N)
  else Result := FFalse;
end;

function TSchemeVM.bNum2Str(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr; N: Double; S: string;
begin
  Arr := CheckN(A,1,'number->string');
  N := NumArg(Arr,0,'number->string');
  if Frac(N) = 0 then S := IntToStr(Trunc(N)) else S := FloatToStr(N);
  Result := MkStr(S);
end;

function TSchemeVM.bStr2Sym(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr;
begin Arr := CheckN(A,1,'string->symbol'); Result := MkSym(StrArg(Arr,0,'string->symbol')); end;

function TSchemeVM.bSym2Str(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr;
begin
  Arr := CheckN(A,1,'symbol->string');
  if Arr[0].Kind <> skSym then raise ESchemeError.Create('symbol->string: not a symbol');
  Result := MkStr(Arr[0].Str);
end;

function TSchemeVM.bStrEq(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr;
begin Arr := CheckN(A,2,'string=?'); Result := MkBool(StrArg(Arr,0,'string=?') = StrArg(Arr,1,'string=?')); end;

function TSchemeVM.bStrLt(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr;
begin Arr := CheckN(A,2,'string<?'); Result := MkBool(StrArg(Arr,0,'string<?') < StrArg(Arr,1,'string<?')); end;

function TSchemeVM.bStrGt(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr;
begin Arr := CheckN(A,2,'string>?'); Result := MkBool(StrArg(Arr,0,'string>?') > StrArg(Arr,1,'string>?')); end;

function TSchemeVM.bStrRef(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr; S: string; I: Integer;
begin
  Arr := CheckN(A,2,'string-ref');
  S := StrArg(Arr,0,'string-ref'); I := Round(NumArg(Arr,1,'string-ref'));
  if (I < 0) or (I >= Length(S)) then raise ESchemeError.Create('string-ref: index out of range');
  Result := MkStr(S[I+1]); { return as 1-char string — no char type }
end;

function TSchemeVM.bStrUp(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr;
begin Arr := CheckN(A,1,'string-upcase'); Result := MkStr(UpperCase(StrArg(Arr,0,'string-upcase'))); end;

function TSchemeVM.bStrDn(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr;
begin Arr := CheckN(A,1,'string-downcase'); Result := MkStr(LowerCase(StrArg(Arr,0,'string-downcase'))); end;

function TSchemeVM.bMakeStr(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr; N: Integer; C: Char;
begin
  Arr := CheckMin(A,1,'make-string');
  N := Round(NumArg(Arr,0,'make-string'));
  if Length(Arr) > 1 then C := Arr[1].Str[1] else C := #0;
  Result := MkStr(StringOfChar(C, N));
end;

{ Type predicates }
function TSchemeVM.bIsNum(A: TSchemeVal): TSchemeVal;
begin Result := MkBool((A.Kind = skPair) and (A.Car.Kind = skNum)); end;

function TSchemeVM.bIsStr(A: TSchemeVal): TSchemeVal;
begin Result := MkBool((A.Kind = skPair) and (A.Car.Kind = skStr)); end;

function TSchemeVM.bIsSym(A: TSchemeVal): TSchemeVal;
begin Result := MkBool((A.Kind = skPair) and (A.Car.Kind = skSym)); end;

function TSchemeVM.bIsBool(A: TSchemeVal): TSchemeVal;
begin Result := MkBool((A.Kind = skPair) and (A.Car.Kind = skBool)); end;

function TSchemeVM.bIsNull(A: TSchemeVal): TSchemeVal;
begin Result := MkBool((A.Kind = skPair) and (A.Car.Kind = skNil)); end;

function TSchemeVM.bIsPair(A: TSchemeVal): TSchemeVal;
begin Result := MkBool((A.Kind = skPair) and (A.Car.Kind = skPair)); end;

function TSchemeVM.bIsProc(A: TSchemeVal): TSchemeVal;
begin Result := MkBool((A.Kind = skPair) and (A.Car.Kind in [skLambda, skBuiltin])); end;

function TSchemeVM.bIsInt(A: TSchemeVal): TSchemeVal;
begin Result := MkBool((A.Kind = skPair) and (A.Car.Kind = skNum) and (Frac(A.Car.Num) = 0)); end;

function TSchemeVM.bIsZero(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr;
begin Arr := CheckN(A,1,'zero?'); Result := MkBool(NumArg(Arr,0,'zero?') = 0); end;

function TSchemeVM.bIsPos(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr;
begin Arr := CheckN(A,1,'positive?'); Result := MkBool(NumArg(Arr,0,'positive?') > 0); end;

function TSchemeVM.bIsNeg(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr;
begin Arr := CheckN(A,1,'negative?'); Result := MkBool(NumArg(Arr,0,'negative?') < 0); end;

function TSchemeVM.bIsEven(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr;
begin Arr := CheckN(A,1,'even?'); Result := MkBool(Round(NumArg(Arr,0,'even?')) mod 2 = 0); end;

function TSchemeVM.bIsOdd(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr;
begin Arr := CheckN(A,1,'odd?'); Result := MkBool(Round(NumArg(Arr,0,'odd?')) mod 2 <> 0); end;

function TSchemeVM.bEq(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr;
begin Arr := CheckN(A,2,'eq?'); Result := MkBool(SEq(Arr[0],Arr[1])); end;

function TSchemeVM.bEqual(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr;
begin Arr := CheckN(A,2,'equal?'); Result := MkBool(SEqual(Arr[0],Arr[1])); end;

{ I/O }
function TSchemeVM.bDisplay(A: TSchemeVal): TSchemeVal;
var V: TSchemeVal;
begin
  V := A;
  while V.Kind = skPair do
  begin
    Write(V.Car.ToDisplay);
    V := V.Cdr;
  end;
  Result := FVoid;
end;

function TSchemeVM.bWrite(A: TSchemeVal): TSchemeVal;
var V: TSchemeVal;
begin
  V := A;
  while V.Kind = skPair do
  begin
    Write(V.Car.ToWrite);
    V := V.Cdr;
  end;
  Result := FVoid;
end;

function TSchemeVM.bNewline(A: TSchemeVal): TSchemeVal;
begin WriteLn; Result := FVoid; end;

function TSchemeVM.bReadLine(A: TSchemeVal): TSchemeVal;
var S: string;
begin ReadLn(S); Result := MkStr(S); end;

function TSchemeVM.bError(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr; Msg: string; I: Integer;
begin
  Arr := CheckMin(A,1,'error');
  Msg := StrArg(Arr,0,'error');
  for I := 1 to High(Arr) do
    Msg := Msg + ' ' + Arr[I].ToWrite;
  raise ESchemeError.Create(Msg);
end;

function TSchemeVM.bVoid(A: TSchemeVal): TSchemeVal;
begin Result := FVoid; end;

function TSchemeVM.bE2I(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr;
begin Arr := CheckN(A,1,'exact->inexact'); Result := MkNum(NumArg(Arr,0,'exact->inexact')); end;

function TSchemeVM.bI2E(A: TSchemeVal): TSchemeVal;
var Arr: TSchemeValArr; N: Double;
begin
  Arr := CheckN(A,1,'inexact->exact');
  N := NumArg(Arr,0,'inexact->exact');
  Result := MkNum(Round(N));
end;

{ ============================================================
  Register all builtins
  ============================================================ }

procedure TSchemeVM.RegisterBuiltins;
  procedure R(const N: string; F: TBuiltinFn);
  begin FGlobal.Def(N, MkBuiltin(N, F)); end;
begin
  R('+',              @bAdd);     R('-',              @bSub);
  R('*',              @bMul);     R('/',              @bDiv);
  R('abs',            @bAbs);     R('quotient',       @bQuot);
  R('remainder',      @bRem);     R('modulo',         @bMod);
  R('expt',           @bExpt);    R('sqrt',           @bSqrt);
  R('floor',          @bFloor);   R('ceiling',        @bCeil);
  R('truncate',       @bTrunc);   R('round',          @bRound);
  R('max',            @bMax);     R('min',            @bMin);
  R('gcd',            @bGcd);     R('lcm',            @bLcm);
  R('=',              @bNumEq);   R('<',              @bLt);
  R('>',              @bGt);      R('<=',             @bLe);
  R('>=',             @bGe);      R('not',            @bNot);
  R('cons',           @bCons);    R('car',            @bCar);
  R('cdr',            @bCdr);     R('caar',           @bCaar);
  R('cadr',           @bCadr);    R('cdar',           @bCdar);
  R('cddr',           @bCddr);    R('list',           @bList);
  R('length',         @bLength);  R('append',         @bAppend);
  R('reverse',        @bReverse); R('list-tail',      @bListTail);
  R('list-ref',       @bListRef); R('assoc',          @bAssoc);
  R('assq',           @bAssq);    R('member',         @bMember);
  R('memq',           @bMemq);    R('map',            @bMap);
  R('for-each',       @bForEach); R('apply',          @bApply);
  R('string-length',  @bStrLen);  R('string-append',  @bStrAppend);
  R('substring',      @bSubstr);  R('string->number', @bStr2Num);
  R('number->string', @bNum2Str); R('string->symbol', @bStr2Sym);
  R('symbol->string', @bSym2Str); R('string=?',       @bStrEq);
  R('string<?',       @bStrLt);   R('string>?',       @bStrGt);
  R('string-ref',     @bStrRef);  R('string-upcase',  @bStrUp);
  R('string-downcase',@bStrDn);   R('make-string',    @bMakeStr);
  R('number?',        @bIsNum);   R('string?',        @bIsStr);
  R('symbol?',        @bIsSym);   R('boolean?',       @bIsBool);
  R('null?',          @bIsNull);  R('pair?',          @bIsPair);
  R('procedure?',     @bIsProc);  R('integer?',       @bIsInt);
  R('zero?',          @bIsZero);  R('positive?',      @bIsPos);
  R('negative?',      @bIsNeg);   R('even?',          @bIsEven);
  R('odd?',           @bIsOdd);   R('eq?',            @bEq);
  R('equal?',         @bEqual);   R('display',        @bDisplay);
  R('write',          @bWrite);   R('newline',        @bNewline);
  R('read-line',      @bReadLine);R('error',          @bError);
  R('void',           @bVoid);
  R('exact->inexact', @bE2I);     R('inexact->exact', @bI2E);

  { Convenient aliases }
  FGlobal.Def('else',    FTrue);
  FGlobal.Def('nil',     FNil);
  FGlobal.Def('#t',      FTrue);
  FGlobal.Def('#f',      FFalse);
end;

{ ============================================================
  TSchemeVM constructor / destructor
  ============================================================ }

constructor TSchemeVM.Create;
begin
  inherited Create;
  FHeap := TObjectList.Create(True);   // owns values
  FEnvs := TObjectList.Create(True);   // owns envs

  { Singletons — allocated first so they are always valid }
  FTrue  := Alloc; FTrue.Kind  := skBool; FTrue.BVal  := True;
  FFalse := Alloc; FFalse.Kind := skBool; FFalse.BVal := False;
  FNil   := Alloc; FNil.Kind   := skNil;
  FVoid  := Alloc; FVoid.Kind  := skVoid;

  FGlobal := TSchemeEnv.Create(nil);
  RegisterBuiltins;
end;

destructor TSchemeVM.Destroy;
begin
  FGlobal.Free;
  FEnvs.Free;   { frees all child envs }
  FHeap.Free;   { frees all values }
  inherited;
end;

{ ============================================================
  Public API
  ============================================================ }

function TSchemeVM.EvalStr(const Source: string): TSchemeVal;
var P: Integer; Last: TSchemeVal; Expr: TSchemeVal;
begin
  P := 1; Last := FVoid;
  while P <= Length(Source) do
  begin
    RSkip(Source, P);
    if P > Length(Source) then Break;
    Expr := RExpr(Source, P);
    if Expr = nil then Break;
    Last := Eval(Expr, FGlobal);
  end;
  Result := Last;
end;

function TSchemeVM.LoadFile(const FileName: string): TSchemeVal;
var SL: TStringList;
begin
  if not FileExists(FileName) then
    raise ESchemeError.Create('load: file not found: ' + FileName);
  SL := TStringList.Create;
  try
    SL.LoadFromFile(FileName);
    Result := EvalStr(SL.Text);
  finally
    SL.Free;
  end;
end;

function TSchemeVM.ReadOne(const Source: string): TSchemeVal;
var P: Integer;
begin
  P := 1;
  Result := RExpr(Source, P);
  if Result = nil then Result := FNil;
end;

procedure TSchemeVM.Define(const Name: string; V: TSchemeVal);
begin
  FGlobal.Def(Name, V);
end;

function TSchemeVM.Lookup(const Name: string): TSchemeVal;
begin
  Result := FGlobal.Get(Name);
end;

{ ---- Public constructors (for plugin / external use) ---- }
function TSchemeVM.MakeNum(N: Double): TSchemeVal;   begin Result := MkNum(N); end;
function TSchemeVM.MakeStr(const S: string): TSchemeVal; begin Result := MkStr(S); end;
function TSchemeVM.MakeSym(const S: string): TSchemeVal; begin Result := MkSym(S); end;
function TSchemeVM.MakePair(A, D: TSchemeVal): TSchemeVal; begin Result := MkPair(A, D); end;
function TSchemeVM.MakeBool(B: Boolean): TSchemeVal; begin Result := MkBool(B); end;

function TSchemeVM.MakeList(const Items: array of TSchemeVal): TSchemeVal;
var I: Integer;
begin
  Result := FNil;
  for I := High(Items) downto 0 do
    Result := MkPair(Items[I], Result);
end;

function TSchemeVM.ToDisplay(V: TSchemeVal): string;
begin
  if V = nil then Result := '' else Result := V.ToDisplay;
end;

end.
