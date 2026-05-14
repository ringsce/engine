unit EkronCombat;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, EkronGame;

type
  // Combat result types
  TCombatOutcome = (coAttackerWins, coDefenderWins, coBothDestroyed, coDefenderSurvives);

  // Combat log entry
  TCombatLogEntry = record
    AttackerName: string;
    DefenderName: string;
    Damage: Integer;
    Outcome: TCombatOutcome;
    Message: string;
  end;

  // Combat resolver
  TEkronCombatSystem = class
  private
    FCombatLog: array of TCombatLogEntry;
    function CanAttack(ACard: TEkronCard): Boolean;
    function CanBeAttacked(ACard: TEkronCard): Boolean;
    procedure AddLogEntry(const AEntry: TCombatLogEntry);
  public
    constructor Create;
    destructor Destroy; override;

    // Core combat functions
    function ResolveCardCombat(AAttacker, ADefender: TEkronCard): TCombatOutcome;
    function DirectPlayerAttack(AAttacker: TEkronCard; var APlayerHealth: Integer): Integer;
    function CanCardAttack(ACard: TEkronCard): Boolean;

    // Combat helpers
    function GetCombatPower(ACard: TEkronCard): Integer;
    function ApplyWeaponBonus(ACard: TEkronCard; AWeapon: TEkronCard): Integer;
    procedure ApplyDamage(ACard: TEkronCard; ADamage: Integer);
    function IsCardAlive(ACard: TEkronCard): Boolean;

    // Effect system
    procedure ApplyEffectCard(AEffect: TEkronCard; ATarget: TEkronCard);

    // Combat log
    function GetLastCombatLog: string;
    function GetCombatLogCount: Integer;
    function GetCombatLogEntry(AIndex: Integer): TCombatLogEntry;
    procedure ClearCombatLog;

    property CombatLogCount: Integer read GetCombatLogCount;
  end;

implementation

{ TEkronCombatSystem }

constructor TEkronCombatSystem.Create;
begin
  inherited Create;
  SetLength(FCombatLog, 0);
end;

destructor TEkronCombatSystem.Destroy;
begin
  SetLength(FCombatLog, 0);
  inherited Destroy;
end;

function TEkronCombatSystem.CanAttack(ACard: TEkronCard): Boolean;
begin
  // Heroes, Allies, and Villains can attack
  Result := ACard.CardType in [ctHero, ctAlly, ctVillain];
end;

function TEkronCombatSystem.CanBeAttacked(ACard: TEkronCard): Boolean;
begin
  // All cards with defense can be attacked (except Effects)
  Result := ACard.CardType <> ctEffect;
end;

procedure TEkronCombatSystem.AddLogEntry(const AEntry: TCombatLogEntry);
begin
  SetLength(FCombatLog, Length(FCombatLog) + 1);
  FCombatLog[High(FCombatLog)] := AEntry;
end;

function TEkronCombatSystem.ResolveCardCombat(AAttacker, ADefender: TEkronCard): TCombatOutcome;
var
  attackPower, defenderHealth: Integer;
  logEntry: TCombatLogEntry;
begin
  Result := coDefenderSurvives;

  if not CanAttack(AAttacker) then
  begin
    logEntry.Message := Format('%s cannot attack!', [AAttacker.Name]);
    AddLogEntry(logEntry);
    Exit;
  end;

  if not CanBeAttacked(ADefender) then
  begin
    logEntry.Message := Format('%s cannot be attacked!', [ADefender.Name]);
    AddLogEntry(logEntry);
    Exit;
  end;

  // Get combat power
  attackPower := GetCombatPower(AAttacker);
  defenderHealth := ADefender.Defense;

  // Initialize log entry
  logEntry.AttackerName := AAttacker.Name;
  logEntry.DefenderName := ADefender.Name;
  logEntry.Damage := attackPower;

  // Resolve combat
  if attackPower >= defenderHealth then
  begin
    // Defender is destroyed
    ADefender.Defense := 0;

    // Check if defender can counter-attack
    if CanAttack(ADefender) and (ADefender.Attack >= AAttacker.Defense) then
    begin
      AAttacker.Defense := 0;
      Result := coBothDestroyed;
      logEntry.Outcome := coBothDestroyed;
      logEntry.Message := Format('%s destroyed %s (ATK:%d) but was also destroyed in counter-attack!',
        [AAttacker.Name, ADefender.Name, attackPower]);
    end
    else
    begin
      Result := coAttackerWins;
      logEntry.Outcome := coAttackerWins;
      logEntry.Message := Format('%s destroyed %s! (ATK:%d vs DEF:%d)',
        [AAttacker.Name, ADefender.Name, attackPower, defenderHealth]);
    end;
  end
  else
  begin
    // Defender survives
    ADefender.Defense := ADefender.Defense - attackPower;

    // Check counter-attack
    if CanAttack(ADefender) then
    begin
      AAttacker.Defense := AAttacker.Defense - ADefender.Attack;

      if AAttacker.Defense <= 0 then
      begin
        Result := coDefenderWins;
        logEntry.Outcome := coDefenderWins;
        logEntry.Message := Format('%s attacked %s but was destroyed in counter-attack! (%s: %d DEF remaining)',
          [AAttacker.Name, ADefender.Name, ADefender.Name, ADefender.Defense]);
      end
      else
      begin
        Result := coDefenderSurvives;
        logEntry.Outcome := coDefenderSurvives;
        logEntry.Message := Format('%s attacked %s. Both survived! (%s: %d DEF, %s: %d DEF)',
          [AAttacker.Name, ADefender.Name, ADefender.Name, ADefender.Defense,
           AAttacker.Name, AAttacker.Defense]);
      end;
    end
    else
    begin
      Result := coDefenderSurvives;
      logEntry.Outcome := coDefenderSurvives;
      logEntry.Message := Format('%s attacked %s! (%s: %d DEF remaining)',
        [AAttacker.Name, ADefender.Name, ADefender.Name, ADefender.Defense]);
    end;
  end;

  AddLogEntry(logEntry);
end;

function TEkronCombatSystem.DirectPlayerAttack(AAttacker: TEkronCard; var APlayerHealth: Integer): Integer;
var
  damage: Integer;
  logEntry: TCombatLogEntry;
begin
  if not CanAttack(AAttacker) then
  begin
    Result := 0;
    Exit;
  end;

  damage := GetCombatPower(AAttacker);
  APlayerHealth := APlayerHealth - damage;

  logEntry.AttackerName := AAttacker.Name;
  logEntry.DefenderName := 'Player';
  logEntry.Damage := damage;
  logEntry.Outcome := coAttackerWins;
  logEntry.Message := Format('%s attacks player directly for %d damage! (Player HP: %d)',
    [AAttacker.Name, damage, APlayerHealth]);

  AddLogEntry(logEntry);
  Result := damage;
end;

function TEkronCombatSystem.CanCardAttack(ACard: TEkronCard): Boolean;
begin
  Result := CanAttack(ACard) and (ACard.Defense > 0);
end;

function TEkronCombatSystem.GetCombatPower(ACard: TEkronCard): Integer;
begin
  // Base attack power
  Result := ACard.Attack;

  // Heroes get +2 bonus
  if ACard.CardType = ctHero then
    Result := Result + 2;

  // Villains get +1 bonus
  if ACard.CardType = ctVillain then
    Result := Result + 1;
end;

function TEkronCombatSystem.ApplyWeaponBonus(ACard: TEkronCard; AWeapon: TEkronCard): Integer;
var
  logEntry: TCombatLogEntry;
begin
  Result := 0;

  if AWeapon.CardType <> ctWeapon then
    Exit;

  // Weapons add their attack value
  Result := AWeapon.Attack;

  // Heroes get double weapon bonus
  if ACard.CardType = ctHero then
    Result := Result * 2;

  logEntry.Message := Format('%s equipped with %s! (+%d ATK)',
    [ACard.Name, AWeapon.Name, Result]);
  AddLogEntry(logEntry);
end;

procedure TEkronCombatSystem.ApplyDamage(ACard: TEkronCard; ADamage: Integer);
var
  logEntry: TCombatLogEntry;
begin
  ACard.Defense := ACard.Defense - ADamage;

  if ACard.Defense < 0 then
    ACard.Defense := 0;

  logEntry.DefenderName := ACard.Name;
  logEntry.Damage := ADamage;

  if ACard.Defense = 0 then
  begin
    logEntry.Outcome := coAttackerWins;
    logEntry.Message := Format('%s takes %d damage and is destroyed!', [ACard.Name, ADamage]);
  end
  else
  begin
    logEntry.Outcome := coDefenderSurvives;
    logEntry.Message := Format('%s takes %d damage! (%d DEF remaining)',
      [ACard.Name, ADamage, ACard.Defense]);
  end;

  AddLogEntry(logEntry);
end;

function TEkronCombatSystem.IsCardAlive(ACard: TEkronCard): Boolean;
begin
  Result := ACard.Defense > 0;
end;

procedure TEkronCombatSystem.ApplyEffectCard(AEffect: TEkronCard; ATarget: TEkronCard);
var
  logEntry: TCombatLogEntry;
begin
  if AEffect.CardType <> ctEffect then
    Exit;

  logEntry.AttackerName := AEffect.Name;
  logEntry.DefenderName := ATarget.Name;

  // Effect cards use their Cost as power level
  case AEffect.Cost of
    1..2: // Weak effect
      begin
        ATarget.Defense := ATarget.Defense + 2;
        logEntry.Message := Format('%s heals %s! (+2 DEF)', [AEffect.Name, ATarget.Name]);
      end;
    3..4: // Medium effect
      begin
        ATarget.Attack := ATarget.Attack + 3;
        logEntry.Message := Format('%s empowers %s! (+3 ATK)', [AEffect.Name, ATarget.Name]);
      end;
    5..6: // Strong effect
      begin
        ATarget.Attack := ATarget.Attack + 2;
        ATarget.Defense := ATarget.Defense + 2;
        logEntry.Message := Format('%s strengthens %s! (+2 ATK/DEF)', [AEffect.Name, ATarget.Name]);
      end;
    else // Very strong effect
      begin
        ATarget.Attack := ATarget.Attack + 5;
        logEntry.Message := Format('%s greatly empowers %s! (+5 ATK)', [AEffect.Name, ATarget.Name]);
      end;
  end;

  AddLogEntry(logEntry);
end;

function TEkronCombatSystem.GetLastCombatLog: string;
begin
  if Length(FCombatLog) > 0 then
    Result := FCombatLog[High(FCombatLog)].Message
  else
    Result := '';
end;

function TEkronCombatSystem.GetCombatLogCount: Integer;
begin
  Result := Length(FCombatLog);
end;

function TEkronCombatSystem.GetCombatLogEntry(AIndex: Integer): TCombatLogEntry;
begin
  if (AIndex >= 0) and (AIndex < Length(FCombatLog)) then
    Result := FCombatLog[AIndex]
  else
  begin
    Result.Message := '';
    Result.Damage := 0;
  end;
end;

procedure TEkronCombatSystem.ClearCombatLog;
begin
  SetLength(FCombatLog, 0);
end;

end.

// ==================================================================
// COMBAT SYSTEM USAGE EXAMPLES
// ==================================================================

(*
// Example 1: Basic card combat
procedure TGame.AttackCard(AAttacker, ADefender: TEkronCard);
var
  combat: TEkronCombatSystem;
  outcome: TCombatOutcome;
begin
  combat := TEkronCombatSystem.Create;
  try
    outcome := combat.ResolveCardCombat(AAttacker, ADefender);

    case outcome of
      coAttackerWins:
        begin
          ShowMessage('Attacker wins!');
          RemoveCard(ADefender); // Remove destroyed defender
        end;
      coDefenderWins:
        begin
          ShowMessage('Defender counter-killed attacker!');
          RemoveCard(AAttacker);
        end;
      coBothDestroyed:
        begin
          ShowMessage('Both cards destroyed!');
          RemoveCard(AAttacker);
          RemoveCard(ADefender);
        end;
      coDefenderSurvives:
        ShowMessage('Defender survives!');
    end;

    // Show combat log
    WriteLn(combat.GetLastCombatLog);
  finally
    combat.Free;
  end;
end;

// Example 2: Direct player attack
procedure TGame.AttackPlayer(AAttacker: TEkronCard);
var
  combat: TEkronCombatSystem;
  damage: Integer;
begin
  combat := TEkronCombatSystem.Create;
  try
    damage := combat.DirectPlayerAttack(AAttacker, FPlayerHealth);

    WriteLn(combat.GetLastCombatLog);

    if FPlayerHealth <= 0 then
    begin
      ShowMessage('Player defeated!');
      EndGame;
    end;
  finally
    combat.Free;
  end;
end;

// Example 3: Apply weapon to card
procedure TGame.EquipWeapon(ACard, AWeapon: TEkronCard);
var
  combat: TEkronCombatSystem;
  bonus: Integer;
begin
  combat := TEkronCombatSystem.Create;
  try
    bonus := combat.ApplyWeaponBonus(ACard, AWeapon);
    ACard.Attack := ACard.Attack + bonus;

    WriteLn(combat.GetLastCombatLog);
  finally
    combat.Free;
  end;
end;

// Example 4: Use effect card
procedure TGame.UseEffect(AEffect, ATarget: TEkronCard);
var
  combat: TEkronCombatSystem;
begin
  combat := TEkronCombatSystem.Create;
  try
    combat.ApplyEffectCard(AEffect, ATarget);
    WriteLn(combat.GetLastCombatLog);

    // Remove effect card after use
    RemoveCard(AEffect);
  finally
    combat.Free;
  end;
end;

// Example 5: Full combat phase with multiple attacks
procedure TGame.ResolveCombatPhase;
var
  combat: TEkronCombatSystem;
  i: Integer;
  attacker, defender: TEkronCard;
begin
  combat := TEkronCombatSystem.Create;
  try
    // Player's turn to attack
    for i := 0 to FPlayer.PlayArea.Count - 1 do
    begin
      attacker := FPlayer.PlayArea[i];

      if combat.CanCardAttack(attacker) then
      begin
        // Check if opponent has blockers
        if FOpponent.PlayArea.Count > 0 then
        begin
          defender := FOpponent.PlayArea[0]; // Simple: attack first card
          combat.ResolveCardCombat(attacker, defender);

          // Remove destroyed cards
          if not combat.IsCardAlive(defender) then
            FOpponent.PlayArea.Remove(defender);
          if not combat.IsCardAlive(attacker) then
            FPlayer.PlayArea.Remove(attacker);
        end
        else
        begin
          // No blockers - direct attack
          combat.DirectPlayerAttack(attacker, FOpponentHealth);
        end;
      end;
    end;

    // Show all combat logs
    WriteLn('=== Combat Log ===');
    for i := 0 to combat.CombatLogCount - 1 do
      WriteLn(combat.GetCombatLogEntry(i).Message);

    // Check win condition
    if FOpponentHealth <= 0 then
    begin
      ShowMessage('You win!');
      EndGame;
    end;
  finally
    combat.Free;
  end;
end;

// Example 6: Advanced - Chain attacks with weapons and effects
procedure TGame.ChainCombo(AHero, AWeapon, AEffect, ATarget: TEkronCard);
var
  combat: TEkronCombatSystem;
  totalBonus: Integer;
begin
  combat := TEkronCombatSystem.Create;
  try
    // Step 1: Apply effect to hero
    combat.ApplyEffectCard(AEffect, AHero);

    // Step 2: Equip weapon
    totalBonus := combat.ApplyWeaponBonus(AHero, AWeapon);
    AHero.Attack := AHero.Attack + totalBonus;

    // Step 3: Attack with boosted hero
    combat.ResolveCardCombat(AHero, ATarget);

    // Show full combo log
    WriteLn('=== Combo Chain ===');
    for var i := 0 to combat.CombatLogCount - 1 do
      WriteLn(combat.GetCombatLogEntry(i).Message);
  finally
    combat.Free;
  end;
end;
*)

// ==================================================================
// INTEGRATION WITH EkronGameEngine
// ==================================================================

(*
// Add to TEkronGameEngine:

type
  TEkronGameEngine = class
  private
    FCombatSystem: TEkronCombatSystem;
    FPlayer1Health: Integer;
    FPlayer2Health: Integer;
    // ... existing fields ...
  public
    constructor Create(...);
    destructor Destroy; override;

    // New combat methods
    procedure AttackCard(AAttackerIdx, ADefenderIdx: Integer; AAttackingPlayer: Integer);
    procedure DirectAttack(AAttackerIdx: Integer; AAttackingPlayer: Integer);
    procedure UseEffectCard(AEffectIdx, ATargetIdx: Integer; AOwningPlayer: Integer);
    function IsGameOver: Boolean;
    function GetWinner: Integer;

    property CombatLog: TEkronCombatSystem read FCombatSystem;
    property Player1Health: Integer read FPlayer1Health;
    property Player2Health: Integer read FPlayer2Health;
  end;

implementation

constructor TEkronGameEngine.Create(...);
begin
  inherited Create;
  FCombatSystem := TEkronCombatSystem.Create;
  FPlayer1Health := 20;
  FPlayer2Health := 20;
  // ... existing code ...
end;

destructor TEkronGameEngine.Destroy;
begin
  FCombatSystem.Free;
  inherited Destroy;
end;

procedure TEkronGameEngine.AttackCard(AAttackerIdx, ADefenderIdx: Integer; AAttackingPlayer: Integer);
var
  attacker, defender: TEkronCard;
  attackingPlayArea, defendingPlayArea: TEkronCardList;
  outcome: TCombatOutcome;
begin
  if AAttackingPlayer = 1 then
  begin
    attackingPlayArea := FPlayer1.PlayArea;
    defendingPlayArea := FPlayer2.PlayArea;
  end
  else
  begin
    attackingPlayArea := FPlayer2.PlayArea;
    defendingPlayArea := FPlayer1.PlayArea;
  end;

  if (AAttackerIdx < 0) or (AAttackerIdx >= attackingPlayArea.Count) then Exit;
  if (ADefenderIdx < 0) or (ADefenderIdx >= defendingPlayArea.Count) then Exit;

  attacker := attackingPlayArea[AAttackerIdx];
  defender := defendingPlayArea[ADefenderIdx];

  outcome := FCombatSystem.ResolveCardCombat(attacker, defender);

  // Remove destroyed cards
  if not FCombatSystem.IsCardAlive(defender) then
    defendingPlayArea.Remove(defender);
  if not FCombatSystem.IsCardAlive(attacker) then
    attackingPlayArea.Remove(attacker);
end;

procedure TEkronGameEngine.DirectAttack(AAttackerIdx: Integer; AAttackingPlayer: Integer);
var
  attacker: TEkronCard;
  targetHealth: PInteger;
begin
  if AAttackingPlayer = 1 then
  begin
    if (AAttackerIdx < 0) or (AAttackerIdx >= FPlayer1.PlayArea.Count) then Exit;
    attacker := FPlayer1.PlayArea[AAttackerIdx];
    targetHealth := @FPlayer2Health;
  end
  else
  begin
    if (AAttackerIdx < 0) or (AAttackerIdx >= FPlayer2.PlayArea.Count) then Exit;
    attacker := FPlayer2.PlayArea[AAttackerIdx];
    targetHealth := @FPlayer1Health;
  end;

  FCombatSystem.DirectPlayerAttack(attacker, targetHealth^);
end;

function TEkronGameEngine.IsGameOver: Boolean;
begin
  Result := (FPlayer1Health <= 0) or (FPlayer2Health <= 0);
end;

function TEkronGameEngine.GetWinner: Integer;
begin
  if FPlayer1Health <= 0 then
    Result := 2
  else if FPlayer2Health <= 0 then
    Result := 1
  else
    Result := 0; // No winner yet
end;
*)
