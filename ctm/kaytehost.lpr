library KayteHost;

{ ============================================================
  KayteHost — kayte built-ins exported as a shared library
  ------------------------------------------------------------
  Builds to:
    kaytehost.dll      (Windows)
    libkaytehost.so    (Linux)
    libkaytehost.dylib (macOS)

  Every exported function uses the TBuiltinFnC signature from
  CTMPluginAPI:

    function(Args: PCTMValue; ArgCount: LongInt): TCTMValue; cdecl;

  This lets a kayte script load this library at runtime and
  call its exports directly:

    let h = dllopen("libkaytehost.so")
    print dllcall(h, "Kayte_ToUpper", "hello")
    print dllcall(h, "Kayte_Call", "sqrt", 144)
    dllclose(h)

  It also gives any C-ABI host (a separate program written in
  C, C++, Rust, etc.) access to kayte's built-in functions via
  the standard dlopen/LoadLibrary + dlsym/GetProcAddress flow,
  using Kayte_Call as a single generic dispatch entry point.

  Note: TCTMValue carries an ansistring field (SVal). cmem is
  used as the first unit below so that ansistrings allocated
  here are freed through the C library allocator — this is what
  lets a host safely call dllclose/soclose after receiving
  string results from this library. Any other native plugin
  library built for dllcall/socall should do the same: put
  "cmem" first in its uses clause.
  ============================================================ }

{$mode objfpc}{$H+}

uses
  cmem, SysUtils, Math, CTMPluginAPI;

(* ---- Helpers to read an argument safely ---- *)
function VArg(Args: PCTMValue; ArgCount: LongInt; I: Integer): TCTMValue;
begin
  if (Args <> nil) and (I < ArgCount) then Result := Args[I]
  else Result := CTMStr('');
end;

function VFloat(Args: PCTMValue; ArgCount: LongInt; I: Integer): Double;
var V: TCTMValue;
begin
  V := VArg(Args, ArgCount, I);
  if V.IsFloat then Result := V.FVal
  else if V.IsString then Result := StrToFloatDef(V.SVal, 0)
  else Result := V.IVal;
end;

(* ============================================================
  String built-ins
  ============================================================ *)

function Kayte_Len(Args: PCTMValue; ArgCount: LongInt): TCTMValue; cdecl;
var V: TCTMValue;
begin
  V := VArg(Args, ArgCount, 0);
  if V.IsString then Result := CTMInt(Length(V.SVal))
  else Result := CTMInt(0);
end;

function Kayte_ToUpper(Args: PCTMValue; ArgCount: LongInt): TCTMValue; cdecl;
begin Result := CTMStr(UpperCase(VArg(Args, ArgCount, 0).SVal)); end;

function Kayte_ToLower(Args: PCTMValue; ArgCount: LongInt): TCTMValue; cdecl;
begin Result := CTMStr(LowerCase(VArg(Args, ArgCount, 0).SVal)); end;

function Kayte_Trim(Args: PCTMValue; ArgCount: LongInt): TCTMValue; cdecl;
begin Result := CTMStr(Trim(VArg(Args, ArgCount, 0).SVal)); end;

function Kayte_Reverse(Args: PCTMValue; ArgCount: LongInt): TCTMValue; cdecl;
var S, T: string; I: Integer;
begin
  S := VArg(Args, ArgCount, 0).SVal;
  T := '';
  for I := Length(S) downto 1 do T := T + S[I];
  Result := CTMStr(T);
end;

function Kayte_IndexOf(Args: PCTMValue; ArgCount: LongInt): TCTMValue; cdecl;
begin
  Result := CTMInt(Pos(VArg(Args, ArgCount, 1).SVal,
                        VArg(Args, ArgCount, 0).SVal) - 1);
end;

function Kayte_Replace(Args: PCTMValue; ArgCount: LongInt): TCTMValue; cdecl;
begin
  Result := CTMStr(StringReplace(VArg(Args, ArgCount, 0).SVal,
                                  VArg(Args, ArgCount, 1).SVal,
                                  VArg(Args, ArgCount, 2).SVal,
                                  [rfReplaceAll]));
end;

(* ============================================================
  Math built-ins
  ============================================================ *)

function Kayte_Abs(Args: PCTMValue; ArgCount: LongInt): TCTMValue; cdecl;
var V: TCTMValue;
begin
  V := VArg(Args, ArgCount, 0);
  if V.IsFloat then Result := CTMFloat(Abs(V.FVal))
  else Result := CTMInt(Abs(V.IVal));
end;

function Kayte_Round(Args: PCTMValue; ArgCount: LongInt): TCTMValue; cdecl;
begin Result := CTMInt(Round(VFloat(Args, ArgCount, 0))); end;

function Kayte_Floor(Args: PCTMValue; ArgCount: LongInt): TCTMValue; cdecl;
begin Result := CTMInt(Floor(VFloat(Args, ArgCount, 0))); end;

function Kayte_Ceil(Args: PCTMValue; ArgCount: LongInt): TCTMValue; cdecl;
begin Result := CTMInt(Ceil(VFloat(Args, ArgCount, 0))); end;

function Kayte_Pow(Args: PCTMValue; ArgCount: LongInt): TCTMValue; cdecl;
begin Result := CTMFloat(Power(VFloat(Args, ArgCount, 0), VFloat(Args, ArgCount, 1))); end;

function Kayte_Sqrt(Args: PCTMValue; ArgCount: LongInt): TCTMValue; cdecl;
begin Result := CTMFloat(Sqrt(VFloat(Args, ArgCount, 0))); end;

function Kayte_Max(Args: PCTMValue; ArgCount: LongInt): TCTMValue; cdecl;
begin
  if VFloat(Args, ArgCount, 0) >= VFloat(Args, ArgCount, 1) then
    Result := VArg(Args, ArgCount, 0)
  else
    Result := VArg(Args, ArgCount, 1);
end;

function Kayte_Min(Args: PCTMValue; ArgCount: LongInt): TCTMValue; cdecl;
begin
  if VFloat(Args, ArgCount, 0) <= VFloat(Args, ArgCount, 1) then
    Result := VArg(Args, ArgCount, 0)
  else
    Result := VArg(Args, ArgCount, 1);
end;

function Kayte_Clamp(Args: PCTMValue; ArgCount: LongInt): TCTMValue; cdecl;
var V, Lo, Hi: Double;
begin
  V  := VFloat(Args, ArgCount, 0);
  Lo := VFloat(Args, ArgCount, 1);
  Hi := VFloat(Args, ArgCount, 2);
  if V < Lo then V := Lo;
  if V > Hi then V := Hi;
  Result := CTMFloat(V);
end;

(* ============================================================
  Conversion built-ins
  ============================================================ *)

function Kayte_ParseInt(Args: PCTMValue; ArgCount: LongInt): TCTMValue; cdecl;
var N: Int64;
begin
  if TryStrToInt64(Trim(VArg(Args, ArgCount, 0).SVal), N) then Result := CTMInt(N)
  else Result := CTMErr('parseInt: invalid integer');
end;

function Kayte_ParseFloat(Args: PCTMValue; ArgCount: LongInt): TCTMValue; cdecl;
var F: Double;
begin
  if TryStrToFloat(Trim(VArg(Args, ArgCount, 0).SVal), F) then Result := CTMFloat(F)
  else Result := CTMErr('parseFloat: invalid float');
end;

function Kayte_ToString(Args: PCTMValue; ArgCount: LongInt): TCTMValue; cdecl;
begin Result := CTMStr(CTMValueToStr(VArg(Args, ArgCount, 0))); end;

(* ============================================================
  Generic dispatcher
  ------------------------------------------------------------
  Kayte_Call(name, arg1, arg2, ...) looks up "name" in the
  table below and calls it with the remaining arguments. This
  is the single entry point a non-FPC host needs to resolve
  (via dlsym/GetProcAddress) to reach every built-in above.
  ============================================================ *)
type
  TEntry = record
    Name: string;
    Fn  : TBuiltinFnC;
  end;

const
  ENTRIES: array[0..18] of TEntry = (
    (Name: 'len';        Fn: @Kayte_Len),
    (Name: 'toUpper';    Fn: @Kayte_ToUpper),
    (Name: 'toLower';    Fn: @Kayte_ToLower),
    (Name: 'trim';       Fn: @Kayte_Trim),
    (Name: 'reverse';    Fn: @Kayte_Reverse),
    (Name: 'indexOf';    Fn: @Kayte_IndexOf),
    (Name: 'replace';    Fn: @Kayte_Replace),
    (Name: 'abs';        Fn: @Kayte_Abs),
    (Name: 'round';      Fn: @Kayte_Round),
    (Name: 'floor';      Fn: @Kayte_Floor),
    (Name: 'ceil';       Fn: @Kayte_Ceil),
    (Name: 'pow';        Fn: @Kayte_Pow),
    (Name: 'sqrt';       Fn: @Kayte_Sqrt),
    (Name: 'max';        Fn: @Kayte_Max),
    (Name: 'min';        Fn: @Kayte_Min),
    (Name: 'clamp';      Fn: @Kayte_Clamp),
    (Name: 'parseInt';   Fn: @Kayte_ParseInt),
    (Name: 'parseFloat'; Fn: @Kayte_ParseFloat),
    (Name: 'toString';   Fn: @Kayte_ToString)
  );

function Kayte_Call(Args: PCTMValue; ArgCount: LongInt): TCTMValue; cdecl;
var
  FName: string;
  I    : Integer;
begin
  FName := VArg(Args, ArgCount, 0).SVal;

  for I := Low(ENTRIES) to High(ENTRIES) do
    if ENTRIES[I].Name = FName then
    begin
      if ArgCount > 1 then
        Exit(ENTRIES[I].Fn(@Args[1], ArgCount - 1))
      else
        Exit(ENTRIES[I].Fn(nil, 0));
    end;

  Result := CTMErr('Kayte_Call: unknown built-in "' + FName + '"');
end;

exports
  Kayte_Len, Kayte_ToUpper, Kayte_ToLower, Kayte_Trim, Kayte_Reverse,
  Kayte_IndexOf, Kayte_Replace,
  Kayte_Abs, Kayte_Round, Kayte_Floor, Kayte_Ceil, Kayte_Pow, Kayte_Sqrt,
  Kayte_Max, Kayte_Min, Kayte_Clamp,
  Kayte_ParseInt, Kayte_ParseFloat, Kayte_ToString,
  Kayte_Call;

begin
end.
