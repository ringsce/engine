unit EkronDice;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils;

type
  // Basic 2D6 result
  TDiceResult = record
    D1, D2: Integer;
    Total: Integer;
  end;

  // Extended dice result for 3D6
  T3DiceResult = record
    D1, D2, D3: Integer;
    Total: Integer;
    IsTriple: Boolean;  // All three dice same
    IsDouble: Boolean;  // Two dice same
    IsStraight: Boolean; // Sequential numbers
  end;

  // Dice check results
  TDiceCheckType = (dctSuccess, dctPartial, dctFailure, dctCritical);

  TDiceCheck = record
    CheckType: TDiceCheckType;
    Roll: Integer;
    Target: Integer;
    Margin: Integer; // How much over/under target
  end;

  // Dice-based game mechanics
  TEkronDiceRoller = class
  private
    FLastRoll2D6: TDiceResult;
    FLastRoll3D6: T3DiceResult;

    function RollD6: Integer;
    function Analyze3D6(D1, D2, D3: Integer): T3DiceResult;
  public
    // Basic rolls
    function Roll2D6: TDiceResult;
    function Roll3D6: T3DiceResult;

    // Advantage/Disadvantage rolls (roll twice, take best/worst)
    function Roll2D6WithAdvantage: TDiceResult;
    function Roll2D6WithDisadvantage: TDiceResult;

    // Checks against target numbers
    function CheckAgainst(Target: Integer; Use3D6: Boolean = False): TDiceCheck;

    // Combat-specific rolls
    function RollForDamage(BaseDamage: Integer): Integer; // Adds variance
    function RollForBlock: Boolean; // 50% chance (7+ on 2D6)
    function RollForCritical: Boolean; // ~16% chance (11+ on 2D6)

    // Special game effects
    function RollForCardDraw: Integer; // Roll determines extra cards (1-3)
    function RollForManaBonus: Integer; // Roll determines extra mana
    function RollForRevive: Boolean; // Chance to revive dead card

    // Properties for checking last rolls
    property LastRoll2D6: TDiceResult read FLastRoll2D6;
    property LastRoll3D6: T3DiceResult read FLastRoll3D6;
  end;

  // Static helper functions for quick access
  function QuickRoll2D6: TDiceResult;
  function QuickRoll3D6: T3DiceResult;

implementation

var
  GlobalDiceRoller: TEkronDiceRoller;

{ Helper Functions }

function QuickRoll2D6: TDiceResult;
begin
  if GlobalDiceRoller = nil then
    GlobalDiceRoller := TEkronDiceRoller.Create;
  Result := GlobalDiceRoller.Roll2D6;
end;

function QuickRoll3D6: T3DiceResult;
begin
  if GlobalDiceRoller = nil then
    GlobalDiceRoller := TEkronDiceRoller.Create;
  Result := GlobalDiceRoller.Roll3D6;
end;

{ TEkronDiceRoller }

function TEkronDiceRoller.RollD6: Integer;
begin
  Result := Random(6) + 1;
end;

function TEkronDiceRoller.Roll2D6: TDiceResult;
begin
  Result.D1 := RollD6;
  Result.D2 := RollD6;
  Result.Total := Result.D1 + Result.D2;
  FLastRoll2D6 := Result;
end;

function TEkronDiceRoller.Analyze3D6(D1, D2, D3: Integer): T3DiceResult;
var
  sorted: array[0..2] of Integer;
  i, j, temp: Integer;
begin
  Result.D1 := D1;
  Result.D2 := D2;
  Result.D3 := D3;
  Result.Total := D1 + D2 + D3;

  // Check for triples
  Result.IsTriple := (D1 = D2) and (D2 = D3);

  // Check for doubles
  Result.IsDouble := ((D1 = D2) or (D2 = D3) or (D1 = D3)) and not Result.IsTriple;

  // Check for straight (sequential numbers)
  sorted[0] := D1;
  sorted[1] := D2;
  sorted[2] := D3;

  // Bubble sort
  for i := 0 to 1 do
    for j := 0 to 1 - i do
      if sorted[j] > sorted[j + 1] then
      begin
        temp := sorted[j];
        sorted[j] := sorted[j + 1];
        sorted[j + 1] := temp;
      end;

  // Check if sequential
  Result.IsStraight := (sorted[1] = sorted[0] + 1) and (sorted[2] = sorted[1] + 1);
end;

function TEkronDiceRoller.Roll3D6: T3DiceResult;
var
  d1, d2, d3: Integer;
begin
  d1 := RollD6;
  d2 := RollD6;
  d3 := RollD6;

  Result := Analyze3D6(d1, d2, d3);
  FLastRoll3D6 := Result;
end;

function TEkronDiceRoller.Roll2D6WithAdvantage: TDiceResult;
var
  roll1, roll2: TDiceResult;
begin
  roll1 := Roll2D6;
  roll2 := Roll2D6;

  if roll2.Total > roll1.Total then
    Result := roll2
  else
    Result := roll1;

  FLastRoll2D6 := Result;
end;

function TEkronDiceRoller.Roll2D6WithDisadvantage: TDiceResult;
var
  roll1, roll2: TDiceResult;
begin
  roll1 := Roll2D6;
  roll2 := Roll2D6;

  if roll2.Total < roll1.Total then
    Result := roll2
  else
    Result := roll1;

  FLastRoll2D6 := Result;
end;

function TEkronDiceRoller.CheckAgainst(Target: Integer; Use3D6: Boolean): TDiceCheck;
var
  roll2d: TDiceResult;
  roll3d: T3DiceResult;
  rollValue: Integer;
begin
  if Use3D6 then
  begin
    roll3d := Roll3D6;
    rollValue := roll3d.Total;

    // Critical success on triples
    if roll3d.IsTriple then
    begin
      Result.CheckType := dctCritical;
      Result.Roll := rollValue;
      Result.Target := Target;
      Result.Margin := rollValue - Target;
      Exit;
    end;
  end
  else
  begin
    roll2d := Roll2D6;
    rollValue := roll2d.Total;

    // Critical success on double 6s
    if (roll2d.D1 = 6) and (roll2d.D2 = 6) then
    begin
      Result.CheckType := dctCritical;
      Result.Roll := rollValue;
      Result.Target := Target;
      Result.Margin := rollValue - Target;
      Exit;
    end;
  end;

  Result.Roll := rollValue;
  Result.Target := Target;
  Result.Margin := rollValue - Target;

  // Determine success level
  if rollValue >= Target + 5 then
    Result.CheckType := dctSuccess
  else if rollValue >= Target then
    Result.CheckType := dctPartial
  else
    Result.CheckType := dctFailure;
end;

function TEkronDiceRoller.RollForDamage(BaseDamage: Integer): Integer;
var
  roll: TDiceResult;
  variance: Integer;
begin
  roll := Roll2D6;

  // Convert 2-12 to -2 to +2 variance
  variance := (roll.Total - 7) div 2;

  Result := BaseDamage + variance;
  if Result < 1 then
    Result := 1; // Minimum 1 damage
end;

function TEkronDiceRoller.RollForBlock: Boolean;
var
  roll: TDiceResult;
begin
  roll := Roll2D6;
  Result := roll.Total >= 7; // 50% chance
end;

function TEkronDiceRoller.RollForCritical: Boolean;
var
  roll: TDiceResult;
begin
  roll := Roll2D6;
  Result := roll.Total >= 11; // ~16% chance (3/18 outcomes)
end;

function TEkronDiceRoller.RollForCardDraw: Integer;
var
  roll: TDiceResult;
begin
  roll := Roll2D6;

  // Map 2D6 result to 1-3 cards
  if roll.Total <= 5 then
    Result := 1
  else if roll.Total <= 9 then
    Result := 2
  else
    Result := 3;
end;

function TEkronDiceRoller.RollForManaBonus: Integer;
var
  roll: T3DiceResult;
begin
  roll := Roll3D6;

  // Base: 1 mana
  Result := 1;

  // Bonuses for special rolls
  if roll.IsTriple then
    Result := 5
  else if roll.IsStraight then
    Result := 3
  else if roll.IsDouble then
    Result := 2;
end;

function TEkronDiceRoller.RollForRevive: Boolean;
var
  roll: T3DiceResult;
begin
  roll := Roll3D6;

  // Revive on triple or straight (rare outcomes)
  Result := roll.IsTriple or roll.IsStraight;
end;

initialization
  Randomize;
  GlobalDiceRoller := nil;

finalization
  if GlobalDiceRoller <> nil then
    GlobalDiceRoller.Free;

end.
