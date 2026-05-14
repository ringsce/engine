unit RNG;
{$mode objfpc}{$H+}
interface
procedure SetRNGSeed(ASeed: UInt32);
function Roll(MaxValue: Integer): Integer;
implementation
var Seed: UInt32 = 0;
procedure SetRNGSeed(ASeed: UInt32);
begin Seed := ASeed; RandSeed := Seed; end;
function Roll(MaxValue: Integer): Integer;
begin Result := Random(MaxValue); end;
initialization
  SetRNGSeed(UInt32(GetTickCount64));
end.