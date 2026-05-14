unit Dice;
{$mode objfpc}{$H+}
interface
type TDiceResult = record D1, D2, Total: Integer; end;
function Roll2D6: TDiceResult;
implementation
uses RNG;
function RollD6: Integer; begin Result := Roll(6) + 1; end;
function Roll2D6: TDiceResult;
begin
  Result.D1 := RollD6;
  Result.D2 := RollD6;
  Result.Total := Result.D1 + Result.D2;
end;
end.