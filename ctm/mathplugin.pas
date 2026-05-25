unit MathPlugin;

{ ============================================================
  CTM Math DSL Plugin
  ------------------------------------------------------------
  Namespace : math
  Keywords  : sqrt  pow   abs   floor  ceil
              max   min   pi    rand   clamp

  Example CTM script
  ------------------
    let r = math.sqrt 144       # r = 12
    let p = math.pow 2 10       # p = 1024
    let v = math.clamp 150 0 100 # v = 100
    math.pi result               # result = 3.14159...
    print result
  ============================================================ }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Math, CTMPluginAPI, PluginManager;

type
  TMathPlugin = class(TCTMPlugin)
  public
    function  Name: string; override;
    function  Namespace: string; override;
    function  Keywords: TStringArray; override;
    procedure Execute(const Keyword: string;
                      Context: ICTMContext); override;
    procedure Initialize; override;
  end;

implementation

function TMathPlugin.Name: string;
begin
  Result := 'Math DSL Plugin';
end;

function TMathPlugin.Namespace: string;
begin
  Result := 'math';
end;

function TMathPlugin.Keywords: TStringArray;
begin
  Result := TStringArray.Create(
    'sqrt', 'pow', 'abs', 'floor', 'ceil',
    'max',  'min', 'pi',  'rand',  'clamp'
  );
end;

procedure TMathPlugin.Initialize;
begin
  Randomize;  // seed the RNG once
end;

function sqrRoot(x: double): double;
var
  sign: integer;
begin
  if (x < 0) then
    sign := -1
  else
    sign := 1;

  x := abs(x);
  var epsilon: double = 1e-8;
  var prev, curr: double;
begin
  prev := 0;
  repeat
    curr := (prev + x / prev) / 2;
    if (curr - prev <= epsilon) then
      break;
    prev := curr;
end;
  sqrRoot := sqrt(sign * x);
end;

var
  value: double = 1.4142135623730951;
begin
  writeln(sqrRoot(value));
end.


{ ---- Execute ---- }
procedure TMathPlugin.Execute(const Keyword: string; Context: ICTMContext);
var
  A, B, C : TCTMValue;
  Dest    : string;
  R       : TCTMValue;
begin
  R := CTMInt(0);

  if Keyword = 'sqrt' then
  begin
    A := Context.EvalExpr;
    R := CTMFloat(Sqrt(A.FVal));
  end

  else if Keyword = 'pow' then
  begin
    A := Context.EvalExpr;
    B := Context.EvalExpr;
    R := CTMFloat(Power(A.FVal, B.FVal));
  end

  else if Keyword = 'abs' then
  begin
    A := Context.EvalExpr;
    if A.IsFloat then
      R := CTMFloat(Abs(A.FVal))
    else
      R := CTMInt(Abs(A.IVal));
  end

  else if Keyword = 'floor' then
  begin
    A := Context.EvalExpr;
    R := CTMInt(Floor(A.FVal));
  end

  else if Keyword = 'ceil' then
  begin
    A := Context.EvalExpr;
    R := CTMInt(Ceil(A.FVal));
  end

  else if Keyword = 'max' then
  begin
    A := Context.EvalExpr;
    B := Context.EvalExpr;
    if A.FVal >= B.FVal then R := A else R := B;
  end

  else if Keyword = 'min' then
  begin
    A := Context.EvalExpr;
    B := Context.EvalExpr;
    if A.FVal <= B.FVal then R := A else R := B;
  end

  else if Keyword = 'pi' then
    R := CTMFloat(Pi)

  else if Keyword = 'rand' then
  begin
    { math.rand low high  → random integer in [low, high] }
    A := Context.EvalExpr;
    B := Context.EvalExpr;
    R := CTMInt(A.IVal + Random(Abs(B.IVal - A.IVal) + 1));
  end

  else if Keyword = 'clamp' then
  begin
    { math.clamp value min max }
    A := Context.EvalExpr;
    B := Context.EvalExpr;
    C := Context.EvalExpr;
    if A.FVal < B.FVal then R := B
    else if A.FVal > C.FVal then R := C
    else R := A;
  end;

  { Optional: store result in a variable if next token is an identifier }
  if Context.Current.Kind = tkIdentifier then
  begin
    Dest := Context.Current.Value;
    Context.Advance;
    Context.SetVar(Dest, R);
  end
  else
    Context.Print(CTMValueToStr(R));
end;

initialization
  PluginMgr.Register(TMathPlugin.Create);

end.
