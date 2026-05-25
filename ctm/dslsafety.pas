unit dslSafety;

{ dslSafety - safe / unsafe instruction engine for the DSL.

  Object Pascal has NO `unsafe` keyword and no `TBool` type. "Safe vs
  unsafe" is a policy THIS unit enforces:

    * every instruction is registered as isSafe or isUnsafe
    * Execute refuses to run an isUnsafe instruction unless the engine
      is currently inside an `unsafe { ... }` block

  Plugin units (sysPlugin, etc.) call RegisterInstruction from their own
  `initialization` section to add their instructions to the registry.

  Structure: interface (declarations) -> implementation (bodies) ->
  initialization -> end.  No C syntax. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils;

type
  { A value in the DSL. Int64 for now; a real engine would use a
    variant record / tagged union to support multiple value types. }
  TDSLValue = Int64;

  { Safety class of an instruction. }
  TInstrSafety = (isSafe, isUnsafe);

  { An instruction handler. A plain procedural type - it carries NO
    directives such as `override` or `unsafe`; those are not legal on a
    procedural type in Object Pascal. }
  TInstrHandler = function(const A, B: TDSLValue): TDSLValue;

  { One registered instruction of the DSL. }
  TInstruction = record
    Name:    string;
    Safety:  TInstrSafety;
    Handler: TInstrHandler;
  end;

  { Raised on any DSL-level fault: an unknown instruction, a safety
    violation, or a runtime fault inside a safe instruction. }
  EDSLError = class(Exception);

{ --- registry: plugins register their instructions here ------------- }
procedure RegisterInstruction(const AName: string; ASafety: TInstrSafety;
  AHandler: TInstrHandler);
function  FindInstruction(const AName: string;
  out Instr: TInstruction): Boolean;
function  InstructionCount: Integer;
procedure ClearInstructions;

{ --- the unsafe-block context (nesting is supported) ---------------- }
procedure EnterUnsafe;        { the DSL calls this on `unsafe {`  }
procedure LeaveUnsafe;        { ... and this on the matching `}`  }
function  InUnsafeBlock: Boolean;

{ --- dispatch: run an instruction by name through the safety gate --- }
function  Execute(const AName: string;
  const A, B: TDSLValue): TDSLValue;

implementation

var
  Registry:    array of TInstruction;
  UnsafeDepth: Integer = 0;   { > 0 means we are inside an unsafe block }

{ ---- registry ------------------------------------------------------- }

procedure RegisterInstruction(const AName: string; ASafety: TInstrSafety;
  AHandler: TInstrHandler);
var
  I: Integer;
begin
  for I := 0 to High(Registry) do
    if SameText(Registry[I].Name, AName) then
      raise EDSLError.CreateFmt(
        'instruction "%s" is already registered', [AName]);

  SetLength(Registry, Length(Registry) + 1);
  Registry[High(Registry)].Name    := AName;
  Registry[High(Registry)].Safety  := ASafety;
  Registry[High(Registry)].Handler := AHandler;
end;

function FindInstruction(const AName: string;
  out Instr: TInstruction): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to High(Registry) do
    if SameText(Registry[I].Name, AName) then
    begin
      Instr  := Registry[I];
      Result := True;
      Exit;
    end;
end;

function InstructionCount: Integer;
begin
  Result := Length(Registry);
end;

procedure ClearInstructions;
begin
  SetLength(Registry, 0);
end;

{ ---- unsafe-block context ------------------------------------------ }

procedure EnterUnsafe;
begin
  Inc(UnsafeDepth);
end;

procedure LeaveUnsafe;
begin
  if UnsafeDepth > 0 then
    Dec(UnsafeDepth)
  else
    raise EDSLError.Create('LeaveUnsafe called without a matching EnterUnsafe');
end;

function InUnsafeBlock: Boolean;
begin
  Result := UnsafeDepth > 0;
end;

{ ---- the safety gate ----------------------------------------------- }

function Execute(const AName: string;
  const A, B: TDSLValue): TDSLValue;
var
  Instr: TInstruction;
begin
  if not FindInstruction(AName, Instr) then
    raise EDSLError.CreateFmt('unknown instruction "%s"', [AName]);

  { This is the one place the safe/unsafe guarantee is enforced:
    an unsafe instruction is rejected BEFORE it ever runs. }
  if (Instr.Safety = isUnsafe) and (not InUnsafeBlock) then
    raise EDSLError.CreateFmt(
      'instruction "%s" is unsafe; it may only run inside an unsafe block',
      [AName]);

  Result := Instr.Handler(A, B);
end;

{ ---- example instruction handlers ----------------------------------
  These show the safe/unsafe distinction. In your real engine they
  would live in a plugin unit (like sysPlugin) which registers them
  from its own `initialization` section - see the bottom of this unit
  for how registration works. }

{ SafeAdd: overflow is a fault, not silent wraparound - like Rust's
  checked arithmetic. {$push}/{$pop} keep the {$Q+}{$R+} setting local
  to this routine. }
function SafeAdd(const A, B: TDSLValue): TDSLValue;
begin
  {$push}{$Q+}{$R+}            // overflow + range checks ON here
  try
    Result := A + B;
  except
    on EIntOverflow do
      raise EDSLError.Create('integer overflow in safe add');
  end;
  {$pop}
end;

{ UnsafeAdd: checks OFF - wraps silently on overflow, like C or Rust's
  wrapping_add. Faster, but the caller owns correctness; that is why it
  is registered as isUnsafe. }
function UnsafeAdd(const A, B: TDSLValue): TDSLValue;
begin
  {$push}{$Q-}{$R-}            // overflow + range checks OFF here
  Result := A + B;
  {$pop}
end;

initialization
  SetLength(Registry, 0);
  UnsafeDepth := 0;

  { A plugin registers its instructions here. These two are built-in
    examples; move them to your own plugin unit when you have one. }
  RegisterInstruction('add',        isSafe,   @SafeAdd);
  RegisterInstruction('unsafe_add', isUnsafe, @UnsafeAdd);

finalization
  SetLength(Registry, 0);

end.
