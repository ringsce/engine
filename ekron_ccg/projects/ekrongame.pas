unit EkronGame;

{$mode objfpc}{$H+}

// USE_SDL3 is passed on the command line (-dUSE_SDL3) to select SDL3
// instead of SDL2; HAS_RENDERER gates the graphics code shared by both.
// The LCL desktop build (ccg.lpr, via projects/ekronccgform.pas) has no SDL
// renderer to hand the engine, so it passes -dNO_SDL_RENDERER to opt out -
// every other build (mobile SDL2/SDL3) is untouched by this and keeps
// HAS_RENDERER on exactly as before.
{$if not defined(USE_SDL3)}
  {$DEFINE USE_SDL2}
{$ifend}
{$IFNDEF NO_SDL_RENDERER}
  {$DEFINE HAS_RENDERER}
{$ENDIF}

{$if defined(USE_SDL3)}
  {$linklib SDL3}
  {$linklib SDL3_ttf}
{$ifend}
{$if defined(USE_SDL2) and not defined(NO_SDL_RENDERER)}
  {$linklib sdl2}
  {$linklib sdl2_ttf}
{$ifend}

interface

uses
  Classes, SysUtils, contnrs  // Added contnrs for TObjectList
  {$if defined(USE_SDL3) and not defined(NO_SDL_RENDERER)}
  , SDL3, SDL3_ttf, SDL3Compat
  {$ifend}
  {$if defined(USE_SDL2) and not defined(NO_SDL_RENDERER)}
  , SDL2, SDL2_ttf, SDL2_image // Required SDL2 units
  {$ifend}
  ;

const
  CARD_BORDER = 5;
  MAX_HAND_SIZE = 10;
  STARTING_HAND_SIZE = 5;
  STARTING_HEALTH = 30;

type
  TCardType = (ctHero, ctWeapon, ctEffect, ctAlly, ctVillain);
  TGamePhase = (gpDraw, gpMain, gpCombat, gpEnd);
  TPlayerType = (ptHuman, ptAI, ptRemote);
  TCombatState = (csIdle, csSelectingAttacker, csSelectingTarget, csResolving);

  // AI Difficulty levels
  TAIDifficulty = (aiEasy, aiMedium, aiHard);

  // Forward declarations
  TEkronCard = class;
  TEkronCardList = class;
  TEkronHand = class;
  TEkronPlayer = class;
  TEkronGameEngine = class;
  TEkronCombatSystem = class;
  TEkronAI = class;

  // Network message types
  TNetworkMessageType = (
    nmConnect, nmDisconnect, nmPlayCard, nmAttack,
    nmEndTurn, nmSyncState, nmChatMessage
  );

  TNetworkMessage = record
    MessageType: TNetworkMessageType;
    PlayerID: Integer;
    CardIndex: Integer;
    TargetIndex: Integer;
    Data: string;
  end;

  // Combat participant
  TCombatParticipant = class
  public
    Card: TEkronCard;
    Owner: TEkronPlayer;
    IsAttacker: Boolean;
    Damage: Integer;
    constructor Create(ACard: TEkronCard; AOwner: TEkronPlayer);
  end;

  // Basic Card Definition
  TEkronCard = class
  private
    FWidth: Integer;
    FHeight: Integer;
    {$ifdef HAS_RENDERER}
    FTexture: PSDL_Texture;
    FBackTexture: PSDL_Texture;
    {$endif}
    FFaceUp: Boolean;
    FIsTapped: Boolean;
    FCurrentAttack: Integer;
    FCurrentDefense: Integer;
  public
    Id: Integer;  // catalog id (0 for legacy/non-catalog cards); see CardCatalog.pas
    CardType: TCardType;
    Name: string;
    Cost: Integer;
    Attack: Integer;
    Defense: Integer;
    HasSummoningSickness: Boolean;

    constructor Create(ACardType: TCardType; AName: string; ACost, AAttack, ADefense: Integer);
    destructor Destroy; override;

    procedure Tap;
    procedure Untap;
    procedure TakeDamage(Amount: Integer);
    procedure ResetStats;
    function CanAttack: Boolean;
    function CanBlock: Boolean;
    function IsDead: Boolean;

    {$ifdef HAS_RENDERER}
    procedure EnsureTextures(ARenderer: PSDL_Renderer; AFont: PTTF_Font; ABackTexture: PSDL_Texture);
    procedure Render(ARenderer: PSDL_Renderer; AX, AY: Integer);
    {$endif}

    property FaceUp: Boolean read FFaceUp write FFaceUp;
    property IsTapped: Boolean read FIsTapped;
    property CurrentAttack: Integer read FCurrentAttack;
    property CurrentDefense: Integer read FCurrentDefense;
    property Width: Integer read FWidth;
    property Height: Integer read FHeight;
  end;

  TEkronCardList = class(TObjectList)
    function GetCard(Index: Integer): TEkronCard;
    property Cards[Index: Integer]: TEkronCard read GetCard; default;
  end;

  TEkronHand = class(TEkronCardList);
  TEkronDeck = class(TEkronCardList);
  TEkronGraveyard = class(TEkronCardList);

  // Combat System
  TEkronCombatSystem = class
  private
    FEngine: TEkronGameEngine;
    FState: TCombatState;
    FAttackers: TObjectList;
    FBlockers: TObjectList;
    FSelectedAttacker: TEkronCard;
    FSelectedTarget: TEkronCard;
  public
    constructor Create(AEngine: TEkronGameEngine);
    destructor Destroy; override;

    procedure StartCombat;
    procedure DeclareAttacker(ACard: TEkronCard);
    procedure DeclareBlocker(ABlocker, AAttacker: TEkronCard);
    procedure ResolveCombat;
    procedure EndCombat;

    function CanDeclareAttacker(ACard: TEkronCard): Boolean;
    function CanDeclareBlocker(ABlocker: TEkronCard): Boolean;

    property State: TCombatState read FState;
    property SelectedAttacker: TEkronCard read FSelectedAttacker write FSelectedAttacker;
  end;

  // AI System
  TEkronAI = class
  private
    FPlayer: TEkronPlayer;
    FOpponent: TEkronPlayer;
    FEngine: TEkronGameEngine;
    FDifficulty: TAIDifficulty;

    function EvaluateBoardState: Integer;
    function EvaluateCard(ACard: TEkronCard): Integer;
    function ShouldPlayCard(ACard: TEkronCard): Boolean;
    function SelectBestCardToPlay: TEkronCard;
    function SelectAttackTarget(AAttacker: TEkronCard): TEkronCard;
    function ShouldBlock(AAttacker: TEkronCard): Boolean;
    function SelectBestBlocker(AAttacker: TEkronCard): TEkronCard;
  public
    constructor Create(APlayer: TEkronPlayer; AOpponent: TEkronPlayer;
                      AEngine: TEkronGameEngine; ADifficulty: TAIDifficulty);

    procedure TakeTurn;
    procedure DeclareAttackers;
    procedure DeclareBlockers;
  end;

  // Player
  TEkronPlayer = class
  private
    FPlayerType: TPlayerType;
    FHealth: Integer;
    FMana: Integer;
    FMaxMana: Integer;
    FAI: TEkronAI;
  public
    Hand: TEkronHand;
    PlayArea: TEkronCardList;
    Deck: TEkronDeck;
    Graveyard: TEkronGraveyard;
    Name: string;

    constructor Create(APlayerType: TPlayerType; const AName: string);
    destructor Destroy; override;

    procedure DrawCard;
    procedure PlayCard(ACard: TEkronCard);
    procedure DiscardCard(ACard: TEkronCard);
    procedure TakeDamage(Amount: Integer);
    procedure Heal(Amount: Integer);
    procedure AddMana(Amount: Integer);
    procedure ResetMana;
    procedure UntapAll;

    function CanPlayCard(ACard: TEkronCard): Boolean;
    function IsDefeated: Boolean;

    procedure SetupAI(AOpponent: TEkronPlayer; AEngine: TEkronGameEngine; ADifficulty: TAIDifficulty);

    property PlayerType: TPlayerType read FPlayerType;
    property Health: Integer read FHealth write FHealth;
    property Mana: Integer read FMana;
    property MaxMana: Integer read FMaxMana;
    property AI: TEkronAI read FAI;
  end;

  // Online/Network Handler
  TEkronNetworkHandler = class
  private
    FConnected: Boolean;
    FPlayerID: Integer;
    FOpponentID: Integer;
    FMessageQueue: TList;
  public
    constructor Create;
    destructor Destroy; override;

    function Connect(const AServerAddress: string; APort: Integer): Boolean;
    procedure Disconnect;
    procedure SendMessage(const AMessage: TNetworkMessage);
    function ReceiveMessage(out AMessage: TNetworkMessage): Boolean;
    procedure ProcessMessages(AEngine: TEkronGameEngine);

    property Connected: Boolean read FConnected;
    property PlayerID: Integer read FPlayerID;
  end;

  // Game Engine
  TEkronGameEngine = class
  private
    {$ifdef HAS_RENDERER}
    FRenderer: PSDL_Renderer;
    FFont: PTTF_Font;
    FCardBackTexture: PSDL_Texture;
    {$endif}
    FCurrentPhase: TGamePhase;
    FActivePlayer: TEkronPlayer;
    FTurnNumber: Integer;
    FCombatSystem: TEkronCombatSystem;
    FNetworkHandler: TEkronNetworkHandler;
    FIsOnlineGame: Boolean;

    procedure CleanupDeadCards(APlayer: TEkronPlayer);
    function GetOpponent(APlayer: TEkronPlayer): TEkronPlayer;
  public
    FPlayer1: TEkronPlayer;
    FPlayer2: TEkronPlayer;

    {$ifdef HAS_RENDERER}
    constructor Create(ARenderer: PSDL_Renderer; AFont: PTTF_Font;
                      ACardWidth, ACardHeight: Integer;
                      APlayer1Type, APlayer2Type: TPlayerType;
                      AAIDifficulty: TAIDifficulty);
    {$else}
    constructor Create(APlayer1Type, APlayer2Type: TPlayerType);
    {$endif}
    destructor Destroy; override;

    procedure StartGame;
    procedure EndTurn;
    procedure NextPhase;

    procedure InitializeDeck(APlayer: TEkronPlayer);
    procedure ShuffleDeck(APlayer: TEkronPlayer);

    // Online multiplayer
    function StartOnlineGame(const AServerAddress: string; APort: Integer): Boolean;
    procedure ProcessNetworkMessages;

    {$ifdef HAS_RENDERER}
    procedure RenderGame;
    procedure RenderUI;
    {$endif}

    property CurrentPhase: TGamePhase read FCurrentPhase;
    property ActivePlayer: TEkronPlayer read FActivePlayer;
    property CombatSystem: TEkronCombatSystem read FCombatSystem;
    property IsOnlineGame: Boolean read FIsOnlineGame;
    property TurnNumber: Integer read FTurnNumber;
  end;

{$ifdef HAS_RENDERER}
function CreateEkronCardBackTexture(ARenderer: PSDL_Renderer; AWidth, AHeight: Integer): PSDL_Texture;
function CreateEkronCardFaceTexture(ARenderer: PSDL_Renderer; AFont: PTTF_Font; ACard: TEkronCard; AWidth, AHeight: Integer): PSDL_Texture;
{$endif}

implementation

{$ifdef HAS_RENDERER}
const
  TypeNames: array[TCardType] of string = ('HERO', 'WEAPON', 'EFFECT', 'ALLY', 'VILLAIN');
{$endif}

{ TCombatParticipant }

constructor TCombatParticipant.Create(ACard: TEkronCard; AOwner: TEkronPlayer);
begin
  inherited Create;
  Card := ACard;
  Owner := AOwner;
  IsAttacker := False;
  Damage := 0;
end;

{ TEkronCard }

constructor TEkronCard.Create(ACardType: TCardType; AName: string; ACost, AAttack, ADefense: Integer);
begin
  inherited Create;
  Id := 0;
  CardType := ACardType;
  Name := AName;
  Cost := ACost;
  Attack := AAttack;
  Defense := ADefense;
  FCurrentAttack := AAttack;
  FCurrentDefense := ADefense;
  FWidth := 70;
  FHeight := 100;
  FFaceUp := True;
  FIsTapped := False;
  HasSummoningSickness := True;
  {$ifdef HAS_RENDERER}
  FTexture := nil;
  FBackTexture := nil;
  {$endif}
end;

destructor TEkronCard.Destroy;
begin
  {$ifdef HAS_RENDERER}
  if FTexture <> nil then
    SDL_DestroyTexture(FTexture);
  {$endif}
  inherited Destroy;
end;

procedure TEkronCard.Tap;
begin
  FIsTapped := True;
end;

procedure TEkronCard.Untap;
begin
  FIsTapped := False;
  HasSummoningSickness := False;
end;

procedure TEkronCard.TakeDamage(Amount: Integer);
begin
  FCurrentDefense := FCurrentDefense - Amount;
end;

procedure TEkronCard.ResetStats;
begin
  FCurrentAttack := Attack;
  FCurrentDefense := Defense;
end;

function TEkronCard.CanAttack: Boolean;
begin
  Result := (not FIsTapped) and (not HasSummoningSickness) and (CardType <> ctEffect);
end;

function TEkronCard.CanBlock: Boolean;
begin
  Result := (not FIsTapped) and (CardType <> ctEffect);
end;

function TEkronCard.IsDead: Boolean;
begin
  Result := FCurrentDefense <= 0;
end;

{ TEkronCardList }

function TEkronCardList.GetCard(Index: Integer): TEkronCard;
begin
  Result := Items[Index] as TEkronCard;
end;

{ TEkronPlayer }

constructor TEkronPlayer.Create(APlayerType: TPlayerType; const AName: string);
begin
  inherited Create;
  FPlayerType := APlayerType;
  Name := AName;
  Hand := TEkronHand.Create;
  PlayArea := TEkronCardList.Create;
  Deck := TEkronDeck.Create;
  Graveyard := TEkronGraveyard.Create;
  FHealth := STARTING_HEALTH;
  FMana := 0;
  FMaxMana := 0;
  FAI := nil;
end;

destructor TEkronPlayer.Destroy;
begin
  if FAI <> nil then
    FAI.Free;
  Hand.Free;
  PlayArea.Free;
  Deck.Free;
  Graveyard.Free;
  inherited Destroy;
end;

procedure TEkronPlayer.DrawCard;
var
  card: TEkronCard;
begin
  if (Deck.Count > 0) and (Hand.Count < MAX_HAND_SIZE) then
  begin
    card := Deck.Cards[0];
    Deck.Extract(card);
    Hand.Add(card);
  end;
end;

procedure TEkronPlayer.PlayCard(ACard: TEkronCard);
begin
  if CanPlayCard(ACard) then
  begin
    FMana := FMana - ACard.Cost;
    Hand.Extract(ACard);
    PlayArea.Add(ACard);
    ACard.HasSummoningSickness := True;
  end;
end;

procedure TEkronPlayer.DiscardCard(ACard: TEkronCard);
begin
  Hand.Extract(ACard);
  Graveyard.Add(ACard);
end;

procedure TEkronPlayer.TakeDamage(Amount: Integer);
begin
  FHealth := FHealth - Amount;
  if FHealth < 0 then
    FHealth := 0;
end;

procedure TEkronPlayer.Heal(Amount: Integer);
begin
  FHealth := FHealth + Amount;
end;

procedure TEkronPlayer.AddMana(Amount: Integer);
begin
  FMana := FMana + Amount;
  if FMana > FMaxMana then
    FMaxMana := FMana;
end;

procedure TEkronPlayer.ResetMana;
begin
  FMana := FMaxMana;
end;

procedure TEkronPlayer.UntapAll;
var
  i: Integer;
begin
  for i := 0 to PlayArea.Count - 1 do
    PlayArea.Cards[i].Untap;
end;

function TEkronPlayer.CanPlayCard(ACard: TEkronCard): Boolean;
begin
  Result := (FMana >= ACard.Cost) and (Hand.IndexOf(ACard) >= 0);
end;

function TEkronPlayer.IsDefeated: Boolean;
begin
  Result := FHealth <= 0;
end;

procedure TEkronPlayer.SetupAI(AOpponent: TEkronPlayer; AEngine: TEkronGameEngine; ADifficulty: TAIDifficulty);
begin
  if FPlayerType = ptAI then
  begin
    if FAI <> nil then
      FAI.Free;
    FAI := TEkronAI.Create(Self, AOpponent, AEngine, ADifficulty);
  end;
end;

{ TEkronCombatSystem }

constructor TEkronCombatSystem.Create(AEngine: TEkronGameEngine);
begin
  inherited Create;
  FEngine := AEngine;
  FState := csIdle;
  FAttackers := TObjectList.Create(False); // Don't own the cards
  FBlockers := TObjectList.Create(False);
  FSelectedAttacker := nil;
  FSelectedTarget := nil;
end;

destructor TEkronCombatSystem.Destroy;
begin
  FAttackers.Free;
  FBlockers.Free;
  inherited Destroy;
end;

procedure TEkronCombatSystem.StartCombat;
begin
  FState := csSelectingAttacker;
  FAttackers.Clear;
  FBlockers.Clear;
  FSelectedAttacker := nil;
end;

procedure TEkronCombatSystem.DeclareAttacker(ACard: TEkronCard);
begin
  if CanDeclareAttacker(ACard) then
  begin
    FAttackers.Add(ACard);
    ACard.Tap;
  end;
end;

procedure TEkronCombatSystem.DeclareBlocker(ABlocker, AAttacker: TEkronCard);
var
  participant: TCombatParticipant;
begin
  if CanDeclareBlocker(ABlocker) then
  begin
    participant := TCombatParticipant.Create(ABlocker, FEngine.FPlayer2);
    participant.IsAttacker := False;
    FBlockers.Add(participant);
    ABlocker.Tap;
  end;
end;

procedure TEkronCombatSystem.ResolveCombat;
var
  i: Integer;
  attacker: TEkronCard;
  defender: TEkronPlayer;
begin
  FState := csResolving;
  defender := FEngine.FPlayer2;

  // Process each attacker
  for i := 0 to FAttackers.Count - 1 do
  begin
    attacker := TEkronCard(FAttackers[i]);

    // Check if blocked
    // Simplified: unblocked damage goes to player
    defender.TakeDamage(attacker.CurrentAttack);
  end;

  EndCombat;
end;

procedure TEkronCombatSystem.EndCombat;
begin
  FState := csIdle;
  FAttackers.Clear;
  FBlockers.Clear;
  FSelectedAttacker := nil;
  FSelectedTarget := nil;
end;

function TEkronCombatSystem.CanDeclareAttacker(ACard: TEkronCard): Boolean;
begin
  Result := ACard.CanAttack and (FEngine.FActivePlayer.PlayArea.IndexOf(ACard) >= 0);
end;

function TEkronCombatSystem.CanDeclareBlocker(ABlocker: TEkronCard): Boolean;
begin
  Result := ABlocker.CanBlock;
end;

{ TEkronAI }

constructor TEkronAI.Create(APlayer: TEkronPlayer; AOpponent: TEkronPlayer;
                           AEngine: TEkronGameEngine; ADifficulty: TAIDifficulty);
begin
  inherited Create;
  FPlayer := APlayer;
  FOpponent := AOpponent;
  FEngine := AEngine;
  FDifficulty := ADifficulty;
end;

function TEkronAI.EvaluateBoardState: Integer;
var
  score: Integer;
  i: Integer;
begin
  score := 0;

  // Evaluate player's board
  score := score + FPlayer.Health * 10;
  for i := 0 to FPlayer.PlayArea.Count - 1 do
    score := score + EvaluateCard(FPlayer.PlayArea.Cards[i]);

  // Subtract opponent's strength
  score := score - FOpponent.Health * 10;
  for i := 0 to FOpponent.PlayArea.Count - 1 do
    score := score - EvaluateCard(FOpponent.PlayArea.Cards[i]);

  Result := score;
end;

function TEkronAI.EvaluateCard(ACard: TEkronCard): Integer;
begin
  Result := ACard.CurrentAttack * 3 + ACard.CurrentDefense * 2;

  case ACard.CardType of
    ctHero: Result := Result * 2;
    ctVillain: Result := Result * 2;
  end;
end;

function TEkronAI.ShouldPlayCard(ACard: TEkronCard): Boolean;
begin
  // Easy: Play randomly
  if FDifficulty = aiEasy then
    Result := Random(100) < 50
  // Medium/Hard: Consider mana curve and board state
  else
    Result := (FPlayer.Mana >= ACard.Cost) and
              ((FPlayer.PlayArea.Count < 5) or (ACard.Cost <= 3));
end;

function TEkronAI.SelectBestCardToPlay: TEkronCard;
var
  i: Integer;
  card, bestCard: TEkronCard;
  bestValue: Integer;
begin
  Result := nil;
  bestCard := nil;
  bestValue := -1;

  for i := 0 to FPlayer.Hand.Count - 1 do
  begin
    card := FPlayer.Hand.Cards[i];
    if FPlayer.CanPlayCard(card) and ShouldPlayCard(card) then
    begin
      if EvaluateCard(card) > bestValue then
      begin
        bestValue := EvaluateCard(card);
        bestCard := card;
      end;
    end;
  end;

  Result := bestCard;
end;

function TEkronAI.SelectAttackTarget(AAttacker: TEkronCard): TEkronCard;
var
  i: Integer;
  target, weakest: TEkronCard;
  weakestDefense: Integer;
begin
  Result := nil;
  weakest := nil;
  weakestDefense := 9999;

  // Find weakest blocker
  for i := 0 to FOpponent.PlayArea.Count - 1 do
  begin
    target := FOpponent.PlayArea.Cards[i];
    if target.CanBlock and (target.CurrentDefense < weakestDefense) then
    begin
      weakestDefense := target.CurrentDefense;
      weakest := target;
    end;
  end;

  Result := weakest;
end;

function TEkronAI.ShouldBlock(AAttacker: TEkronCard): Boolean;
begin
  // Easy: Block randomly
  if FDifficulty = aiEasy then
    Result := Random(100) < 30
  // Medium: Block if health is low
  else if FDifficulty = aiMedium then
    Result := FPlayer.Health <= 15
  // Hard: Strategic blocking
  else
    Result := (FPlayer.Health <= 20) or (AAttacker.CurrentAttack >= 5);
end;

function TEkronAI.SelectBestBlocker(AAttacker: TEkronCard): TEkronCard;
var
  i: Integer;
  blocker, best: TEkronCard;
begin
  Result := nil;
  best := nil;

  for i := 0 to FPlayer.PlayArea.Count - 1 do
  begin
    blocker := FPlayer.PlayArea.Cards[i];
    if blocker.CanBlock then
    begin
      // Prefer blockers that can survive or trade favorably
      if (best = nil) or
         ((blocker.CurrentDefense >= AAttacker.CurrentAttack) and
          (blocker.CurrentAttack >= AAttacker.CurrentDefense)) then
        best := blocker;
    end;
  end;

  Result := best;
  // Note: AAttacker comparison logic above
end;

procedure TEkronAI.TakeTurn;
var
  cardToPlay: TEkronCard;
begin
  // Main phase - play cards
  while FPlayer.Mana > 0 do
  begin
    cardToPlay := SelectBestCardToPlay;
    if cardToPlay = nil then
      Break;
    FPlayer.PlayCard(cardToPlay);
  end;
end;

procedure TEkronAI.DeclareAttackers;
var
  i: Integer;
  card: TEkronCard;
begin
  for i := 0 to FPlayer.PlayArea.Count - 1 do
  begin
    card := FPlayer.PlayArea.Cards[i];
    if card.CanAttack then
    begin
      // Attack aggressively on Hard, cautiously on Easy
      if (FDifficulty = aiHard) or
         ((FDifficulty = aiMedium) and (Random(100) < 70)) or
         ((FDifficulty = aiEasy) and (Random(100) < 40)) then
        FEngine.CombatSystem.DeclareAttacker(card);
    end;
  end;
end;

procedure TEkronAI.DeclareBlockers;
var
  i: Integer;
  attacker, blocker: TEkronCard;
begin
  for i := 0 to FEngine.CombatSystem.FAttackers.Count - 1 do
  begin
    attacker := TEkronCard(FEngine.CombatSystem.FAttackers[i]);
    if ShouldBlock(attacker) then
    begin
      blocker := SelectBestBlocker(attacker);
      if blocker <> nil then
        FEngine.CombatSystem.DeclareBlocker(blocker, attacker);
    end;
  end;
end;

{ TEkronNetworkHandler }

constructor TEkronNetworkHandler.Create;
begin
  inherited Create;
  FConnected := False;
  FPlayerID := -1;
  FOpponentID := -1;
  FMessageQueue := TList.Create;
end;

destructor TEkronNetworkHandler.Destroy;
begin
  Disconnect;
  FMessageQueue.Free;
  inherited Destroy;
end;

function TEkronNetworkHandler.Connect(const AServerAddress: string; APort: Integer): Boolean;
begin
  // Placeholder for actual network implementation
  // In a real implementation, this would use sockets (Synapse, Indy, etc.)
  // Example: FSocket.Connect(AServerAddress, APort);
  FConnected := True;
  FPlayerID := Random(1000);
  Result := True;
end;

procedure TEkronNetworkHandler.Disconnect;
begin
  FConnected := False;
  FPlayerID := -1;
  FOpponentID := -1;
end;

procedure TEkronNetworkHandler.SendMessage(const AMessage: TNetworkMessage);
begin
  // Placeholder for actual network send
  // Would serialize message and send via socket
  // Example: FSocket.SendBuffer(@AMessage, SizeOf(AMessage));
end;

function TEkronNetworkHandler.ReceiveMessage(out AMessage: TNetworkMessage): Boolean;
begin
  // Placeholder for actual network receive
  // Would deserialize from socket buffer
  // Example: Result := FSocket.ReceiveBuffer(@AMessage, SizeOf(AMessage)) > 0;
  Result := False;
end;

procedure TEkronNetworkHandler.ProcessMessages(AEngine: TEkronGameEngine);
var
  msg: TNetworkMessage;
begin
  while ReceiveMessage(msg) do
  begin
    case msg.MessageType of
      nmPlayCard:
        begin
          // Process remote card play
        end;
      nmAttack:
        begin
          // Process remote attack
        end;
      nmEndTurn:
        begin
          AEngine.EndTurn;
        end;
    end;
  end;
end;

{ TEkronGameEngine }

{$ifdef HAS_RENDERER}
constructor TEkronGameEngine.Create(ARenderer: PSDL_Renderer; AFont: PTTF_Font;
                                   ACardWidth, ACardHeight: Integer;
                                   APlayer1Type, APlayer2Type: TPlayerType;
                                   AAIDifficulty: TAIDifficulty);
begin
  inherited Create;
  FRenderer := ARenderer;
  FFont := AFont;
  FCardBackTexture := CreateEkronCardBackTexture(ARenderer, ACardWidth, ACardHeight);

  FPlayer1 := TEkronPlayer.Create(APlayer1Type, 'Player 1');
  FPlayer2 := TEkronPlayer.Create(APlayer2Type, 'Player 2');

  FCombatSystem := TEkronCombatSystem.Create(Self);
  FNetworkHandler := TEkronNetworkHandler.Create;
  FIsOnlineGame := False;
  FTurnNumber := 1;
  FCurrentPhase := gpDraw;
  FActivePlayer := FPlayer1;

  // Setup AI if needed
  if APlayer1Type = ptAI then
    FPlayer1.SetupAI(FPlayer2, Self, AAIDifficulty);
  if APlayer2Type = ptAI then
    FPlayer2.SetupAI(FPlayer1, Self, AAIDifficulty);
end;
{$else}
constructor TEkronGameEngine.Create(APlayer1Type, APlayer2Type: TPlayerType);
begin
  inherited Create;

  FPlayer1 := TEkronPlayer.Create(APlayer1Type, 'Player 1');
  FPlayer2 := TEkronPlayer.Create(APlayer2Type, 'Player 2');

  FCombatSystem := TEkronCombatSystem.Create(Self);
  FNetworkHandler := TEkronNetworkHandler.Create;
  FIsOnlineGame := False;
  FTurnNumber := 1;
  FCurrentPhase := gpDraw;
  FActivePlayer := FPlayer1;

  // Setup AI if needed (default to medium difficulty)
  if APlayer1Type = ptAI then
    FPlayer1.SetupAI(FPlayer2, Self, aiMedium);
  if APlayer2Type = ptAI then
    FPlayer2.SetupAI(FPlayer1, Self, aiMedium);
end;
{$endif}

destructor TEkronGameEngine.Destroy;
begin
  {$ifdef HAS_RENDERER}
  if FCardBackTexture <> nil then
    SDL_DestroyTexture(FCardBackTexture);
  {$endif}
  FCombatSystem.Free;
  FNetworkHandler.Free;
  FPlayer1.Free;
  FPlayer2.Free;
  inherited Destroy;
end;

procedure TEkronGameEngine.StartGame;
var
  i: Integer;
begin
  // Initialize decks
  InitializeDeck(FPlayer1);
  InitializeDeck(FPlayer2);

  ShuffleDeck(FPlayer1);
  ShuffleDeck(FPlayer2);

  // Draw starting hands
  for i := 1 to STARTING_HAND_SIZE do
  begin
    FPlayer1.DrawCard;
    FPlayer2.DrawCard;
  end;

  // Set starting mana
  FPlayer1.AddMana(1);
  FPlayer2.AddMana(1);

  FActivePlayer := FPlayer1;
  FCurrentPhase := gpDraw;
end;

procedure TEkronGameEngine.InitializeDeck(APlayer: TEkronPlayer);
var
  i: Integer;
  card: TEkronCard;
begin
  // Create a sample deck (30 cards)
  for i := 1 to 5 do
  begin
    card := TEkronCard.Create(ctHero, 'Brave Knight', 3, 4, 4);
    APlayer.Deck.Add(card);
  end;

  for i := 1 to 8 do
  begin
    card := TEkronCard.Create(ctAlly, 'Soldier', 2, 2, 2);
    APlayer.Deck.Add(card);
  end;

  for i := 1 to 6 do
  begin
    card := TEkronCard.Create(ctWeapon, 'Steel Sword', 2, 3, 0);
    APlayer.Deck.Add(card);
  end;

  for i := 1 to 5 do
  begin
    card := TEkronCard.Create(ctVillain, 'Dark Sorcerer', 4, 5, 3);
    APlayer.Deck.Add(card);
  end;

  for i := 1 to 6 do
  begin
    card := TEkronCard.Create(ctEffect, 'Fireball', 1, 3, 0);
    APlayer.Deck.Add(card);
  end;
end;

procedure TEkronGameEngine.ShuffleDeck(APlayer: TEkronPlayer);
var
  i, j: Integer;
  temp: TEkronCard;
begin
  Randomize;
  for i := APlayer.Deck.Count - 1 downto 1 do
  begin
    j := Random(i + 1);
    temp := APlayer.Deck.Cards[i];
    APlayer.Deck.Items[i] := APlayer.Deck.Items[j];
    APlayer.Deck.Items[j] := temp;
  end;
end;

procedure TEkronGameEngine.EndTurn;
begin
  // Clean up dead cards
  CleanupDeadCards(FActivePlayer);
  CleanupDeadCards(GetOpponent(FActivePlayer));

  // Switch active player
  if FActivePlayer = FPlayer1 then
    FActivePlayer := FPlayer2
  else
  begin
    FActivePlayer := FPlayer1;
    Inc(FTurnNumber);
  end;

  // Start of turn actions
  FActivePlayer.UntapAll;
  FActivePlayer.AddMana(1); // Increase max mana each turn
  FActivePlayer.ResetMana; // Restore mana to max
  FCurrentPhase := gpDraw;

  // Draw card
  FActivePlayer.DrawCard;

  // AI takes turn if it's their turn
  if (FActivePlayer.PlayerType = ptAI) and (FActivePlayer.AI <> nil) then
  begin
    NextPhase; // Move to main phase
    FActivePlayer.AI.TakeTurn;
    NextPhase; // Move to combat phase
    FActivePlayer.AI.DeclareAttackers;
    FCombatSystem.ResolveCombat;
    EndTurn; // AI ends turn
  end
  else
    NextPhase;
end;

procedure TEkronGameEngine.NextPhase;
begin
  case FCurrentPhase of
    gpDraw: FCurrentPhase := gpMain;
    gpMain:
      begin
        FCurrentPhase := gpCombat;
        FCombatSystem.StartCombat;
      end;
    gpCombat:
      begin
        FCurrentPhase := gpEnd;
        // ResolveCombat applies declared attackers' damage and calls
        // EndCombat itself - calling EndCombat directly here (as this used
        // to do) skipped the damage step entirely, so declared attacks
        // never did anything for a human player advancing phase by phase.
        FCombatSystem.ResolveCombat;
      end;
    gpEnd: ; // Stay in end phase until EndTurn is called
  end;
end;

procedure TEkronGameEngine.CleanupDeadCards(APlayer: TEkronPlayer);
var
  i: Integer;
  card: TEkronCard;
begin
  for i := APlayer.PlayArea.Count - 1 downto 0 do
  begin
    card := APlayer.PlayArea.Cards[i];
    if card.IsDead then
    begin
      APlayer.PlayArea.Extract(card);
      APlayer.Graveyard.Add(card);
    end;
  end;
end;

function TEkronGameEngine.GetOpponent(APlayer: TEkronPlayer): TEkronPlayer;
begin
  if APlayer = FPlayer1 then
    Result := FPlayer2
  else
    Result := FPlayer1;
end;

function TEkronGameEngine.StartOnlineGame(const AServerAddress: string; APort: Integer): Boolean;
begin
  Result := FNetworkHandler.Connect(AServerAddress, APort);
  FIsOnlineGame := Result;

  if Result then
  begin
    // Set player 2 as remote
    FPlayer2.Free;
    FPlayer2 := TEkronPlayer.Create(ptRemote, 'Remote Player');
  end;
end;

procedure TEkronGameEngine.ProcessNetworkMessages;
begin
  if FIsOnlineGame then
    FNetworkHandler.ProcessMessages(Self);
end;

{$ifdef HAS_RENDERER}

{ SDL2 Texture Creation Functions }

function CreateEkronCardBackTexture(ARenderer: PSDL_Renderer; AWidth, AHeight: Integer): PSDL_Texture;
var
  tex: PSDL_Texture;
  oldTarget: PSDL_Texture;
  rect: TSDL_Rect;
begin
  Result := nil;
  tex := SDL_CreateTexture(ARenderer, SDL_PIXELFORMAT_RGBA8888, SDL_TEXTUREACCESS_TARGET, AWidth, AHeight);
  if tex = nil then Exit;

  oldTarget := SDL_GetRenderTarget(ARenderer);
  SDL_SetRenderTarget(ARenderer, tex);

  // Navy background
  SDL_SetRenderDrawColor(ARenderer, 0, 0, 128, 255);
  rect.x := 0; rect.y := 0; rect.w := AWidth; rect.h := AHeight;
  SDL_RenderFillRect(ARenderer, @rect);

  // Border
  SDL_SetRenderDrawColor(ARenderer, 255, 215, 0, 255); // Gold
  rect.x := CARD_BORDER; rect.y := CARD_BORDER; rect.w := AWidth - CARD_BORDER * 2; rect.h := AHeight - CARD_BORDER * 2;
  SDL_RenderDrawRect(ARenderer, @rect);

  // Draw X pattern
  SDL_SetRenderDrawColor(ARenderer, 255, 215, 0, 255);
  SDL_RenderDrawLine(ARenderer, 20, 20, AWidth - 20, AHeight - 20);
  SDL_RenderDrawLine(ARenderer, AWidth - 20, 20, 20, AHeight - 20);

  SDL_SetRenderTarget(ARenderer, oldTarget);
  Result := tex;
end;

function CreateEkronCardFaceTexture(ARenderer: PSDL_Renderer; AFont: PTTF_Font; ACard: TEkronCard; AWidth, AHeight: Integer): PSDL_Texture;
const
  TypeColors: array[TCardType] of TSDL_Color = (
    (r:255; g:0; b:0; a:255),      // Hero - Red
    (r:192; g:192; b:192; a:255),  // Weapon - Silver
    (r:128; g:0; b:128; a:255),    // Effect - Purple
    (r:0; g:128; b:0; a:255),      // Ally - Green
    (r:128; g:0; b:0; a:255)       // Villain - Maroon
  );
var
  tex, tmpTex: PSDL_Texture;
  oldTarget: PSDL_Texture;
  rect: TSDL_Rect;
  surface: PSDL_Surface;
  white, black: TSDL_Color;
  CachedImagePath: string;
begin
  Result := nil;

  // Prefer downloaded card art (see CardCatalog.pas) over the procedural
  // rendering below; falls through to procedural drawing if no art is
  // cached yet, so the game keeps working with zero backend changes.
  if ACard.Id > 0 then
  begin
    CachedImagePath := 'assets/cards_cache/' + IntToStr(ACard.Id) + '.png';
    if FileExists(CachedImagePath) then
    begin
      Result := IMG_LoadTexture(ARenderer, PAnsiChar(CachedImagePath));
      if Result <> nil then Exit;
    end;
  end;

  if AFont = nil then Exit;

  white.r := 255; white.g := 255; white.b := 255; white.a := 255;
  black.r := 0; black.g := 0; black.b := 0; black.a := 255;

  tex := SDL_CreateTexture(ARenderer, SDL_PIXELFORMAT_RGBA8888, SDL_TEXTUREACCESS_TARGET, AWidth, AHeight);
  if tex = nil then Exit;

  oldTarget := SDL_GetRenderTarget(ARenderer);
  SDL_SetRenderTarget(ARenderer, tex);

  // White background
  SDL_SetRenderDrawColor(ARenderer, 255, 255, 255, 255);
  SDL_RenderClear(ARenderer);

  // Type header
  SDL_SetRenderDrawColor(ARenderer, TypeColors[ACard.CardType].r, TypeColors[ACard.CardType].g,
                         TypeColors[ACard.CardType].b, TypeColors[ACard.CardType].a);
  rect.x := CARD_BORDER; rect.y := CARD_BORDER; rect.w := AWidth - CARD_BORDER * 2; rect.h := 25;
  SDL_RenderFillRect(ARenderer, @rect);

  // Type name
  surface := TTF_RenderUTF8_Blended(AFont, PAnsiChar(AnsiString(TypeNames[ACard.CardType])), white);
  if surface <> nil then
  begin
    tmpTex := SDL_CreateTextureFromSurface(ARenderer, surface);
    if tmpTex <> nil then
    begin
      rect.x := 10; rect.y := 10; rect.w := surface^.w; rect.h := surface^.h;
      SDL_RenderCopy(ARenderer, tmpTex, nil, @rect);
      SDL_DestroyTexture(tmpTex);
    end;
    SDL_FreeSurface(surface);
  end;

  // Cost circle (top right)
  SDL_SetRenderDrawColor(ARenderer, 255, 255, 0, 255);
  rect.x := AWidth - 35; rect.y := 5; rect.w := 30; rect.h := 30;
  SDL_RenderFillRect(ARenderer, @rect);

  // Cost number
  surface := TTF_RenderUTF8_Blended(AFont, PAnsiChar(AnsiString(IntToStr(ACard.Cost))), black);
  if surface <> nil then
  begin
    tmpTex := SDL_CreateTextureFromSurface(ARenderer, surface);
    if tmpTex <> nil then
    begin
      rect.x := AWidth - 25; rect.y := 12; rect.w := surface^.w; rect.h := surface^.h;
      SDL_RenderCopy(ARenderer, tmpTex, nil, @rect);
      SDL_DestroyTexture(tmpTex);
    end;
    SDL_FreeSurface(surface);
  end;

  // Card name
  surface := TTF_RenderUTF8_Blended(AFont, PAnsiChar(AnsiString(ACard.Name)), black);
  if surface <> nil then
  begin
    tmpTex := SDL_CreateTextureFromSurface(ARenderer, surface);
    if tmpTex <> nil then
    begin
      rect.x := 10; rect.y := 40; rect.w := surface^.w; rect.h := surface^.h;
      SDL_RenderCopy(ARenderer, tmpTex, nil, @rect);
      SDL_DestroyTexture(tmpTex);
    end;
    SDL_FreeSurface(surface);
  end;

  // Image area (gray box)
  SDL_SetRenderDrawColor(ARenderer, 200, 200, 200, 255);
  rect.x := CARD_BORDER; rect.y := 60; rect.w := AWidth - CARD_BORDER * 2; rect.h := AHeight - 140;
  SDL_RenderFillRect(ARenderer, @rect);

  // Tapped indicator (if tapped, draw diagonal line)
  if ACard.IsTapped then
  begin
    SDL_SetRenderDrawColor(ARenderer, 255, 0, 0, 255);
    SDL_RenderDrawLine(ARenderer, 0, 0, AWidth, AHeight);
    SDL_RenderDrawLine(ARenderer, 0, AHeight, AWidth, 0);
  end;

  // Stats (if not Effect)
  if ACard.CardType <> ctEffect then
  begin
    // Attack (red circle)
    SDL_SetRenderDrawColor(ARenderer, 255, 0, 0, 255);
    rect.x := 10; rect.y := AHeight - 35; rect.w := 30; rect.h := 30;
    SDL_RenderFillRect(ARenderer, @rect);

    surface := TTF_RenderUTF8_Blended(AFont, PAnsiChar(AnsiString(IntToStr(ACard.CurrentAttack))), white);
    if surface <> nil then
    begin
      tmpTex := SDL_CreateTextureFromSurface(ARenderer, surface);
      if tmpTex <> nil then
      begin
        rect.x := 20; rect.y := AHeight - 27; rect.w := surface^.w; rect.h := surface^.h;
        SDL_RenderCopy(ARenderer, tmpTex, nil, @rect);
        SDL_DestroyTexture(tmpTex);
      end;
      SDL_FreeSurface(surface);
    end;

    // Defense (blue circle)
    SDL_SetRenderDrawColor(ARenderer, 0, 0, 255, 255);
    rect.x := AWidth - 40; rect.y := AHeight - 35; rect.w := 30; rect.h := 30;
    SDL_RenderFillRect(ARenderer, @rect);

    surface := TTF_RenderUTF8_Blended(AFont, PAnsiChar(AnsiString(IntToStr(ACard.CurrentDefense))), white);
    if surface <> nil then
    begin
      tmpTex := SDL_CreateTextureFromSurface(ARenderer, surface);
      if tmpTex <> nil then
      begin
        rect.x := AWidth - 30; rect.y := AHeight - 27; rect.w := surface^.w; rect.h := surface^.h;
        SDL_RenderCopy(ARenderer, tmpTex, nil, @rect);
        SDL_DestroyTexture(tmpTex);
      end;
      SDL_FreeSurface(surface);
    end;
  end;

  SDL_SetRenderTarget(ARenderer, oldTarget);
  Result := tex;
end;

{ TEkronCard SDL2 Methods }

procedure TEkronCard.EnsureTextures(ARenderer: PSDL_Renderer; AFont: PTTF_Font; ABackTexture: PSDL_Texture);
begin
  // Recreate texture if card state changed (for tapped indicator)
  if (FTexture <> nil) and FIsTapped then
  begin
    SDL_DestroyTexture(FTexture);
    FTexture := nil;
  end;

  if FTexture = nil then
    FTexture := CreateEkronCardFaceTexture(ARenderer, AFont, Self, FWidth, FHeight);
  FBackTexture := ABackTexture;
end;

procedure TEkronCard.Render(ARenderer: PSDL_Renderer; AX, AY: Integer);
var
  dst: TSDL_Rect;
  tex: PSDL_Texture;
begin
  dst.x := AX; dst.y := AY; dst.w := FWidth; dst.h := FHeight;

  if FFaceUp then
    tex := FTexture
  else
    tex := FBackTexture;

  if tex <> nil then
    SDL_RenderCopy(ARenderer, tex, nil, @dst);
end;

{ TEkronGameEngine SDL2 Methods }

procedure TEkronGameEngine.RenderGame;
var
  i: Integer;
  card: TEkronCard;
  x, y: Integer;
begin
  // Render Player 2 hand (top - face down)
  x := 50;
  y := 20;
  for i := 0 to FPlayer2.Hand.Count - 1 do
  begin
    card := FPlayer2.Hand.Cards[i];
    card.FaceUp := False;
    card.EnsureTextures(FRenderer, FFont, FCardBackTexture);
    card.Render(FRenderer, x, y);
    x := x + 80;
  end;

  // Render Player 2 play area
  x := 50;
  y := 150;
  for i := 0 to FPlayer2.PlayArea.Count - 1 do
  begin
    card := FPlayer2.PlayArea.Cards[i];
    card.FaceUp := True;
    card.EnsureTextures(FRenderer, FFont, FCardBackTexture);
    card.Render(FRenderer, x, y);
    x := x + 80;
  end;

  // Render Player 1 play area
  x := 50;
  y := 300;
  for i := 0 to FPlayer1.PlayArea.Count - 1 do
  begin
    card := FPlayer1.PlayArea.Cards[i];
    card.EnsureTextures(FRenderer, FFont, FCardBackTexture);
    card.Render(FRenderer, x, y);
    x := x + 80;
  end;

  // Render Player 1 hand (bottom)
  x := 50;
  y := 450;
  for i := 0 to FPlayer1.Hand.Count - 1 do
  begin
    card := FPlayer1.Hand.Cards[i];
    card.EnsureTextures(FRenderer, FFont, FCardBackTexture);
    card.Render(FRenderer, x, y);
    x := x + 80;
  end;

  // Render UI
  RenderUI;
end;

procedure TEkronGameEngine.RenderUI;
var
  surface: PSDL_Surface;
  texture: PSDL_Texture;
  rect: TSDL_Rect;
  text: string;
  white: TSDL_Color;
begin
  white.r := 255; white.g := 255; white.b := 255; white.a := 255;

  // Player 1 Info
  text := Format('P1 HP: %d  Mana: %d/%d', [FPlayer1.Health, FPlayer1.Mana, FPlayer1.MaxMana]);
  surface := TTF_RenderUTF8_Blended(FFont, PAnsiChar(AnsiString(text)), white);
  if surface <> nil then
  begin
    texture := SDL_CreateTextureFromSurface(FRenderer, surface);
    if texture <> nil then
    begin
      rect.x := 10; rect.y := 560; rect.w := surface^.w; rect.h := surface^.h;
      SDL_RenderCopy(FRenderer, texture, nil, @rect);
      SDL_DestroyTexture(texture);
    end;
    SDL_FreeSurface(surface);
  end;

  // Player 2 Info
  text := Format('P2 HP: %d  Mana: %d/%d', [FPlayer2.Health, FPlayer2.Mana, FPlayer2.MaxMana]);
  surface := TTF_RenderUTF8_Blended(FFont, PAnsiChar(AnsiString(text)), white);
  if surface <> nil then
  begin
    texture := SDL_CreateTextureFromSurface(FRenderer, surface);
    if texture <> nil then
    begin
      rect.x := 10; rect.y := 5; rect.w := surface^.w; rect.h := surface^.h;
      SDL_RenderCopy(FRenderer, texture, nil, @rect);
      SDL_DestroyTexture(texture);
    end;
    SDL_FreeSurface(surface);
  end;

  // Current Phase
  case FCurrentPhase of
    gpDraw: text := 'Phase: DRAW';
    gpMain: text := 'Phase: MAIN';
    gpCombat: text := 'Phase: COMBAT';
    gpEnd: text := 'Phase: END';
  end;

  if FActivePlayer = FPlayer1 then
    text := text + ' - Your Turn'
  else
    text := text + ' - Opponent Turn';

  surface := TTF_RenderUTF8_Blended(FFont, PAnsiChar(AnsiString(text)), white);
  if surface <> nil then
  begin
    texture := SDL_CreateTextureFromSurface(FRenderer, surface);
    if texture <> nil then
    begin
      rect.x := 250; rect.y := 280; rect.w := surface^.w; rect.h := surface^.h;
      SDL_RenderCopy(FRenderer, texture, nil, @rect);
      SDL_DestroyTexture(texture);
    end;
    SDL_FreeSurface(surface);
  end;

  // Turn number
  text := Format('Turn: %d', [FTurnNumber]);
  surface := TTF_RenderUTF8_Blended(FFont, PAnsiChar(AnsiString(text)), white);
  if surface <> nil then
  begin
    texture := SDL_CreateTextureFromSurface(FRenderer, surface);
    if texture <> nil then
    begin
      rect.x := 700; rect.y := 280; rect.w := surface^.w; rect.h := surface^.h;
      SDL_RenderCopy(FRenderer, texture, nil, @rect);
      SDL_DestroyTexture(texture);
    end;
    SDL_FreeSurface(surface);
  end;
end;

{$endif} // USE_SDL2

end.
