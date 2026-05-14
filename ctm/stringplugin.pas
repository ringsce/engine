unit StringPlugin;

{ ============================================================
  CTM String DSL Plugin
  ------------------------------------------------------------
  Namespace : str
  Keywords  : upper  lower  len   concat  substr
              trim   replace  find  repeat  reverse

  Example CTM script
  ------------------
    let name = "hello world"
    str.upper name result      # result = "HELLO WORLD"
    str.len   name n           # n = 11
    str.concat "foo" "bar" out # out = "foobar"
    str.substr name 6 5 out    # out = "world"
    print result
  ============================================================ }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, StrUtils, CTMPluginAPI, PluginManager;

type
  TStringPlugin = class(TCTMPlugin)
  public
    function  Name: string; override;
    function  Namespace: string; override;
    function  Keywords: TStringArray; override;
    procedure Execute(const Keyword: string;
                      Context: ICTMContext); override;
  end;

implementation

{ ---- Helpers ---- }

function ReadStringArg(Context: ICTMContext): string;
var
  V: TCTMValue;
begin
  V := Context.EvalExpr;
  Result := V.SVal;
end;

procedure StoreOrPrint(const Val: TCTMValue; Context: ICTMContext);
var
  Dest: string;
begin
  if Context.Current.Kind = tkIdentifier then
  begin
    Dest := Context.Current.Value;
    Context.Advance;
    Context.SetVar(Dest, Val);
  end
  else
    Context.Print(CTMValueToStr(Val));
end;

{ ---- Plugin implementation ---- }

function TStringPlugin.Name: string;
begin
  Result := 'String DSL Plugin';
end;

function TStringPlugin.Namespace: string;
begin
  Result := 'str';
end;

function TStringPlugin.Keywords: TStringArray;
begin
  Result := TStringArray.Create(
    'upper', 'lower', 'len',    'concat', 'substr',
    'trim',  'replace','find',  'repeat', 'reverse'
  );
end;

procedure TStringPlugin.Execute(const Keyword: string; Context: ICTMContext);
var
  S, T, U : string;
  A, B    : TCTMValue;
  N, M    : Int64;
  R       : TCTMValue;
  I       : Integer;
begin
  R := CTMStr('');

  if Keyword = 'upper' then
  begin
    S := ReadStringArg(Context);
    R := CTMStr(UpperCase(S));
  end

  else if Keyword = 'lower' then
  begin
    S := ReadStringArg(Context);
    R := CTMStr(LowerCase(S));
  end

  else if Keyword = 'len' then
  begin
    S := ReadStringArg(Context);
    R := CTMInt(Length(S));
  end

  else if Keyword = 'concat' then
  begin
    { str.concat <a> <b> [dest] — concatenate two strings }
    S := ReadStringArg(Context);
    T := ReadStringArg(Context);
    R := CTMStr(S + T);
  end

  else if Keyword = 'substr' then
  begin
    { str.substr <str> <start> <length> [dest] }
    S := ReadStringArg(Context);
    A := Context.EvalExpr;   // 1-based start
    B := Context.EvalExpr;   // length
    R := CTMStr(Copy(S, A.IVal, B.IVal));
  end

  else if Keyword = 'trim' then
  begin
    S := ReadStringArg(Context);
    R := CTMStr(Trim(S));
  end

  else if Keyword = 'replace' then
  begin
    { str.replace <str> <old> <new> [dest] }
    S := ReadStringArg(Context);
    T := ReadStringArg(Context);
    U := ReadStringArg(Context);
    R := CTMStr(StringReplace(S, T, U, [rfReplaceAll]));
  end

  else if Keyword = 'find' then
  begin
    { str.find <haystack> <needle> [dest]  — 1-based pos, 0 if not found }
    S := ReadStringArg(Context);
    T := ReadStringArg(Context);
    R := CTMInt(Pos(T, S));
  end

  else if Keyword = 'repeat' then
  begin
    { str.repeat <str> <n> [dest] }
    S := ReadStringArg(Context);
    A := Context.EvalExpr;
    T := '';
    for I := 1 to A.IVal do
      T := T + S;
    R := CTMStr(T);
  end

  else if Keyword = 'reverse' then
  begin
    S := ReadStringArg(Context);
    T := '';
    for I := Length(S) downto 1 do
      T := T + S[I];
    R := CTMStr(T);
  end;

  StoreOrPrint(R, Context);
end;

initialization
  PluginMgr.Register(TStringPlugin.Create);

end.
