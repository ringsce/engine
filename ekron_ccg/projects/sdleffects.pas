unit SDLEffects;

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Math, SDL2, Generics.Collections;

type
  { Simple struct to hold card animation state }
  TCardAnimation = record
    { Target position (where the card should end up) }
    TargetX: Integer;
    TargetY: Integer;
    { Current position (used for drawing) }
    CurrentX: Double;
    CurrentY: Double;
    { Starting position }
    StartX: Double;
    StartY: Double;
    { Animation time management }
    Duration: Double; // Total time for animation (in seconds)
    ElapsedTime: Double;
    { Stores the index of the card in the hand it belongs to (Player or Dealer) }
    HandIndex: Integer;
  end;

  { Card Animation Manager Class }
  TSDLEffects = class(TObject)
  private
    FAnimations: specialize TList<TCardAnimation>;
  public
    constructor Create;
    destructor Destroy; override;

    { Adds a new card animation }
    procedure AddCardDealAnimation(StartRect: TSDL_Rect; EndX, EndY: Integer; CardHandIndex: Integer; DurationSec: Double);

    { Updates all running animations. Call this in your main Update loop. }
    procedure Update(DeltaTime: Double);

    { Returns the current animated position of a card by its index in the Hand's list of cards.
      Returns True if an active animation is found for that HandIndex. }
    function GetAnimatedPositionByHandIndex(AHandIndex: Integer; out X, Y: Integer): Boolean;

    { Removes an animation by the card's index in the Hand list (used after animation completes) }
    procedure RemoveAnimationByHandIndex(AHandIndex: Integer);
  end;

implementation

{ Helper function to clamp a value between min and max }
function Clamp(Value, MinVal, MaxVal: Double): Double;
begin
  if Value < MinVal then
    Result := MinVal
  else if Value > MaxVal then
    Result := MaxVal
  else
    Result := Value;
end;

{ TSDLEffects }

constructor TSDLEffects.Create;
begin
  FAnimations := specialize TList<TCardAnimation>.Create;
end;

destructor TSDLEffects.Destroy;
begin
  FAnimations.Free;
  inherited Destroy;
end;

procedure TSDLEffects.AddCardDealAnimation(StartRect: TSDL_Rect; EndX, EndY: Integer; CardHandIndex: Integer; DurationSec: Double);
var
  Anim: TCardAnimation;
begin
  RemoveAnimationByHandIndex(CardHandIndex);

  Anim.TargetX := EndX;
  Anim.TargetY := EndY;
  Anim.StartX := StartRect.x;
  Anim.StartY := StartRect.y;
  Anim.CurrentX := StartRect.x;
  Anim.CurrentY := StartRect.y;
  Anim.Duration := DurationSec;
  Anim.ElapsedTime := 0.0;
  Anim.HandIndex := CardHandIndex;

  FAnimations.Add(Anim);
end;

procedure TSDLEffects.Update(DeltaTime: Double);
var
  i: Integer;
  Progress, EaseValue: Double;
  Anim: TCardAnimation;
begin
  for i := FAnimations.Count - 1 downto 0 do
  begin
    Anim := FAnimations[i];
    Anim.ElapsedTime := Anim.ElapsedTime + DeltaTime;

    if Anim.Duration > 0 then
      Progress := Clamp(Anim.ElapsedTime / Anim.Duration, 0.0, 1.0)
    else
      Progress := 1.0;

    // Ease out quad: decelerating to zero velocity
    EaseValue := -1.0 * Progress * (Progress - 2.0);

    // Interpolate between start and target positions
    Anim.CurrentX := Anim.StartX + (Anim.TargetX - Anim.StartX) * EaseValue;
    Anim.CurrentY := Anim.StartY + (Anim.TargetY - Anim.StartY) * EaseValue;

    FAnimations[i] := Anim;

    // Remove completed animations
    if Progress >= 1.0 then
      FAnimations.Delete(i);
  end;
end;

function TSDLEffects.GetAnimatedPositionByHandIndex(AHandIndex: Integer; out X, Y: Integer): Boolean;
var
  Anim: TCardAnimation;
begin
  Result := False;
  for Anim in FAnimations do
  begin
    if Anim.HandIndex = AHandIndex then
    begin
      X := Round(Anim.CurrentX);
      Y := Round(Anim.CurrentY);
      Result := True;
      Exit;
    end;
  end;
end;

procedure TSDLEffects.RemoveAnimationByHandIndex(AHandIndex: Integer);
var
  i: Integer;
begin
  for i := FAnimations.Count - 1 downto 0 do
  begin
    if FAnimations[i].HandIndex = AHandIndex then
    begin
      FAnimations.Delete(i);
      Exit;
    end;
  end;
end;

end.
