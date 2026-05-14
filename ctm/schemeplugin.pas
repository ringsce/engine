unit SchemePlugin;

{ ============================================================
  CTM Scheme DSL Plugin
  ------------------------------------------------------------
  Namespace : scheme
  Keywords  : eval   load   define  get   repl
              call   reset  version

  Bridges the SchemeVM to the CTM interpreter so CTM scripts
  can run Scheme code inline, share variables in both
  directions, and load full .scm files.

  Example CTM script
  ------------------
    # evaluate inline Scheme
    scheme.eval "(+ 1 2 3)" result
    print result                         # 6

    # define in Scheme, read back in CTM
    scheme.eval "(define fib (lambda (n) (if (< n 2) n (+ (fib (- n 1)) (fib (- n 2))))))"
    scheme.call "fib" 10 fibResult
    print fibResult                      # 55

    # push a CTM variable into Scheme
    let x = 42
    scheme.define "ctm-x" x
    scheme.eval "(* ctm-x 2)" doubled
    print doubled                        # 84

    # load a whole .scm file
    scheme.load "mylib.scm"

    # interactive REPL (blocks until EOF / (exit))
    scheme.repl
  ============================================================ }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, CTMPluginAPI, PluginManager, SchemeVM;

type
  TSchemePlugin = class(TCTMPlugin)
  private
    FVM: TSchemeVM;

    { Convert a CTMValue → TSchemeVal }
    function CTM2S(const V: TCTMValue): TSchemeVal;

    { Convert a TSchemeVal → CTMValue }
    function S2CTM(V: TSchemeVal): TCTMValue;

    { Evaluate Scheme source and return a TCTMValue }
    function RunScheme(const Src: string): TCTMValue;

    { Read one string/identifier argument and return the raw string }
    function ReadStringArg(Context: ICTMContext): string;

  public
    constructor Create;
    destructor  Destroy; override;

    function  Name: string; override;
    function  Namespace: string; override;
    function  Keywords: TStringArray; override;
    procedure Execute(const Keyword: string; Context: ICTMContext); override;
    procedure Initialize; override;
    procedure Finalize; override;
  end;

implementation

{ ============================================================
  Constructor / destructor
  ============================================================ }

constructor TSchemePlugin.Create;
begin
  inherited Create;
  FVM := TSchemeVM.Create;
end;

destructor TSchemePlugin.Destroy;
begin
  FVM.Free;
  inherited;
end;

{ ============================================================
  Value converters
  ============================================================ }

function TSchemePlugin.CTM2S(const V: TCTMValue): TSchemeVal;
begin
  if V.IsString then
    Result := FVM.MakeStr(V.SVal)
  else if V.IsFloat then
    Result := FVM.MakeNum(V.FVal)
  else
    Result := FVM.MakeNum(V.IVal);
end;

function TSchemePlugin.S2CTM(V: TSchemeVal): TCTMValue;
begin
  if V = nil then
  begin
    Result := CTMStr('');
    Exit;
  end;
  case V.Kind of
    skNum  :
      if Frac(V.Num) = 0 then Result := CTMInt(Round(V.Num))
      else                     Result := CTMFloat(V.Num);
    skStr  : Result := CTMStr(V.Str);
    skSym  : Result := CTMStr(V.Str);
    skBool : if V.BVal then Result := CTMInt(1) else Result := CTMInt(0);
    skNil  : Result := CTMStr('()');
    skVoid : Result := CTMStr('');
    skPair : Result := CTMStr(FVM.ToDisplay(V));
    else     Result := CTMStr(FVM.ToDisplay(V));
  end;
end;

function TSchemePlugin.RunScheme(const Src: string): TCTMValue;
var
  V: TSchemeVal;
begin
  try
    V := FVM.EvalStr(Src);
    Result := S2CTM(V);
  except
    on E: ESchemeError do
    begin
      WriteLn('[scheme] Error: ', E.Message);
      Result := CTMStr('');
    end;
  end;
end;

function TSchemePlugin.ReadStringArg(Context: ICTMContext): string;
var
  V: TCTMValue;
begin
  V := Context.EvalExpr;
  Result := V.SVal;
end;

{ ============================================================
  Plugin metadata
  ============================================================ }

function TSchemePlugin.Name: string;
begin
  Result := 'Scheme VM Plugin (SchemeVM ' + SCHEMEVM_VERSION + ')';
end;

function TSchemePlugin.Namespace: string;
begin
  Result := 'scheme';
end;

function TSchemePlugin.Keywords: TStringArray;
begin
  Result := TStringArray.Create(
    'eval',    // scheme.eval "<src>" [dest]
    'load',    // scheme.load "<file.scm>"
    'define',  // scheme.define "<name>" <ctm-expr>
    'get',     // scheme.get "<name>" <dest>
    'call',    // scheme.call "<proc>" arg... dest
    'repl',    // scheme.repl — interactive REPL until EOF/(exit)
    'reset',   // scheme.reset — fresh VM environment
    'version'  // scheme.version — print VM version
  );
end;

procedure TSchemePlugin.Initialize;
begin
  WriteLn('[scheme] VM ready (', SCHEMEVM_VERSION, ')');
end;

procedure TSchemePlugin.Finalize;
begin
  { FVM freed in destructor }
end;

{ ============================================================
  Execute dispatch
  ============================================================ }

procedure TSchemePlugin.Execute(const Keyword: string; Context: ICTMContext);
var
  Src, Name, Line: string;
  V              : TCTMValue;
  SV             : TSchemeVal;
  Dest           : string;
  ProcName       : string;
  ArgList        : TSchemeVal;
  Tok            : TToken;
  Input          : string;

  { Store result in destination variable or print it }
  procedure Store(const R: TCTMValue);
  begin
    if Context.Current.Kind = tkIdentifier then
    begin
      Dest := Context.Current.Value;
      Context.Advance;
      Context.SetVar(Dest, R);
    end
    else if (R.SVal <> '') or R.IsFloat or (R.IVal <> 0) then
      Context.Print(CTMValueToStr(R));
  end;

begin
  { ---- scheme.eval "<scheme-source>" [dest] ---- }
  if Keyword = 'eval' then
  begin
    Src := ReadStringArg(Context);
    V   := RunScheme(Src);
    Store(V);
  end

  { ---- scheme.load "<filename.scm>" ---- }
  else if Keyword = 'load' then
  begin
    Src := ReadStringArg(Context);
    try
      FVM.LoadFile(Src);
      Context.Print('[scheme.load] Loaded: ' + Src);
    except
      on E: Exception do
        Context.Print('[scheme.load] Error: ' + E.Message);
    end;
  end

  { ---- scheme.define "<name>" <ctm-expr> ---- }
  else if Keyword = 'define' then
  begin
    Name := ReadStringArg(Context);
    V    := Context.EvalExpr;
    SV   := CTM2S(V);
    FVM.Define(Name, SV);
  end

  { ---- scheme.get "<scheme-var>" <ctm-dest> ---- }
  else if Keyword = 'get' then
  begin
    Name := ReadStringArg(Context);
    try
      SV := FVM.Lookup(Name);
      V  := S2CTM(SV);
    except
      on E: ESchemeError do
      begin
        Context.Print('[scheme.get] ' + E.Message);
        V := CTMStr('');
      end;
    end;
    if Context.Current.Kind = tkIdentifier then
    begin
      Dest := Context.Current.Value;
      Context.Advance;
      Context.SetVar(Dest, V);
    end;
  end

  { ---- scheme.call "<proc>" arg... [dest] ----
    Evaluates a Scheme procedure by name with CTM args.
    The last identifier on the line is the destination variable.
    Example: scheme.call "fib" 10 result  }
  else if Keyword = 'call' then
  begin
    ProcName := ReadStringArg(Context);

    { Collect arguments until we hit end / non-expr token }
    var Args: array of TSchemeVal;
    SetLength(Args, 0);
    var LastIdent: string := '';
    var LastIdentSet: Boolean := False;

    while (Context.Current.Kind in [tkNumber, tkFloat, tkString, tkIdentifier]) do
    begin
      { Peek: if this is the LAST identifier and nothing follows, it's the dest }
      Tok := Context.Current;
      V   := Context.EvalExpr;

      { If we've already set an identifier we thought was the dest, push it as arg }
      if LastIdentSet then
      begin
        SetLength(Args, Length(Args)+1);
        Args[High(Args)] := FVM.MakeNum(Context.GetVar(LastIdent).IVal);
        LastIdentSet := False;
      end;

      { A plain identifier at the end could be the dest variable }
      if (Tok.Kind = tkIdentifier) and
         not (Context.Current.Kind in [tkNumber, tkFloat, tkString, tkIdentifier]) then
      begin
        LastIdent    := Tok.Value;
        LastIdentSet := True;
      end
      else
      begin
        SetLength(Args, Length(Args)+1);
        Args[High(Args)] := CTM2S(V);
      end;
    end;

    { Build Scheme arg list and call }
    ArgList := FVM.SNil;
    var I: Integer;
    for I := High(Args) downto 0 do
      ArgList := FVM.MakePair(Args[I], ArgList);

    try
      SV := FVM.Lookup(ProcName);
      var CallSrc := '(' + ProcName;
      { Re-encode args as Scheme source — simpler approach }
      for I := 0 to High(Args) do
        CallSrc := CallSrc + ' ' + FVM.ToDisplay(Args[I]);
      CallSrc := CallSrc + ')';
      V := RunScheme(CallSrc);
    except
      on E: Exception do
      begin
        V := CTMStr('');
        Context.Print('[scheme.call] Error: ' + E.Message);
      end;
    end;

    if LastIdentSet then
      Context.SetVar(LastIdent, V)
    else
      Store(V);
  end

  { ---- scheme.repl — interactive read-eval-print loop ---- }
  else if Keyword = 'repl' then
  begin
    WriteLn('');
    WriteLn('CTM Scheme REPL v', SCHEMEVM_VERSION);
    WriteLn('Type Scheme expressions, (exit) or Ctrl-D to quit.');
    WriteLn('');
    while True do
    try
      Write('scheme> ');
      ReadLn(Input);
      if (Trim(Input) = '') then Continue;
      if (Trim(Input) = '(exit)') or (Trim(Input) = ',quit') then Break;
      var Res := FVM.EvalStr(Input);
      if (Res <> nil) and (Res.Kind <> skVoid) then
        WriteLn('; => ', Res.ToWrite);
    except
      on E: ESchemeError do
        WriteLn('; Error: ', E.Message);
      on E: EReadError do Break;  { EOF / Ctrl-D }
    end;
    WriteLn('');
  end

  { ---- scheme.reset — discard VM state, start fresh ---- }
  else if Keyword = 'reset' then
  begin
    FVM.Free;
    FVM := TSchemeVM.Create;
    Context.Print('[scheme.reset] Fresh VM environment created.');
  end

  { ---- scheme.version ---- }
  else if Keyword = 'version' then
    Context.Print('SchemeVM ' + SCHEMEVM_VERSION);
end;

initialization
  PluginMgr.Register(TSchemePlugin.Create);

end.
