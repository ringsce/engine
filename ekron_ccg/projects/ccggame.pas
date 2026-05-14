{*******************************************************************************
  Ekron CCG - Main Game Unit

  Card game implementation using DirectX 10 with 256MB VRAM optimization

  Author: Rings CE Team
  License: GPL-3.0
*******************************************************************************}

unit CCGGame;

{$mode objfpc}{$H+}
{$modeswitch advancedrecords}

interface

uses
  Windows, SysUtils, Classes, DX10Renderer, D3DX10, Math;

type
  TCardType = (ctCreature, ctSpell, ctArtifact, ctEnchantment);
  TCardRarity = (crCommon, crUncommon, crRare, crLegendary);

  { Card data structure }
  TCardData = record
    ID: Integer;
    Name: string;
    CardType: TCardType;
    Rarity: TCardRarity;
    Cost: Integer;
    Attack: Integer;
    Defense: Integer;
    Description: string;
    TexturePath: string;
    IsPlayable: Boolean;
    IsSelected: Boolean;
  end;

  { Card class }
  TCard = class
  private
    FData: TCardData;
    FTexture: TCardTexture;
    FPosX, FPosY: Single;
    FScale: Single;
    FRotation: Single;
    FAnimationTime: Single;
    FRenderer: TDX10Renderer;
  public
    constructor Create(ARenderer: TDX10Renderer; const AData: TCardData);
    destructor Destroy; override;

    procedure Update(ADeltaTime: Single);
    procedure Render(AGlowIntensity: Single = 0.0);

    function IsPointInside(X, Y: Integer): Boolean;

    property Data: TCardData read FData write FData;
    property PosX: Single read FPosX write FPosX;
    property PosY: Single read FPosY write FPosY;
    property Scale: Single read FScale write FScale;
    property Selected: Boolean read FData.IsSelected write FData.IsSelected;
  end;

  TCardArray = array of TCard;

  { Player class }
  TPlayer = class
  private
    FHand: TCardArray;
    FBattlefield: TCardArray;
    FGraveyard: TCardArray;
    FDeck: TCardArray;
    FMana: Integer;
    FMaxMana: Integer;
    FHealth: Integer;
    FName: string;
  public
    constructor Create(const AName: string);
    destructor Destroy; override;

    procedure DrawCard;
    procedure PlayCard(ACard: TCard; ASlotIndex: Integer);
    procedure DiscardCard(ACard: TCard);

    procedure AddMana(AAmount: Integer);
    procedure TakeDamage(AAmount: Integer);

    property Hand: TCardArray read FHand;
    property Battlefield: TCardArray read FBattlefield;
    property Mana: Integer read FMana write FMana;
    property MaxMana: Integer read FMaxMana write FMaxMana;
    property Health: Integer read FHealth write FHealth;
    property Name: string read FName;
  end;

  { Game board class }
  TGameBoard = class
  private
    FRenderer: TDX10Renderer;
    FPlayer1: TPlayer;
    FPlayer2: TPlayer;
    FSelectedCard: TCard;
    FBoardWidth: Integer;
    FBoardHeight: Integer;
    FCurrentTurn: Integer;
  public
    constructor Create(ARenderer: TDX10Renderer; AWidth, AHeight: Integer);
    destructor Destroy; override;

    procedure Update(ADeltaTime: Single);
    procedure Render;

    procedure HandleMouseClick(X, Y: Integer; AButton: Integer);
    procedure HandleMouseMove(X, Y: Integer);

    procedure StartGame;
    procedure EndTurn;

    property Player1: TPlayer read FPlayer1;
    property Player2: TPlayer read FPlayer2;
    property SelectedCard: TCard read FSelectedCard;
  end;

  { Main game class }
  TGameState = (gsMainMenu, gsDeckBuilding, gsInGame, gsEndGame);

  TEkronCCGGame = class
  private
    FRenderer: TDX10Renderer;
    FGameBoard: TGameBoard;
    FWindowHandle: HWND;
    FScreenWidth: Integer;
    FScreenHeight: Integer;
    FGameState: TGameState;
    FRunning: Boolean;
    FLastFrameTime: Int64;
    FFrequency: Int64;

    function GetDeltaTime: Single;
  public
    constructor Create;
    destructor Destroy; override;

    function Initialize(AHwnd: HWND; AWidth, AHeight: Integer): Boolean;
    procedure Shutdown;

    procedure Run;
    procedure Frame;
    procedure Render;
    procedure HandleInput;

    property Running: Boolean read FRunning write FRunning;
    property GameState: TGameState read FGameState write FGameState;
  end;

implementation

{ TCard }

constructor TCard.Create(ARenderer: TDX10Renderer; const AData: TCardData);
begin
  inherited Create;
  FRenderer := ARenderer;
  FData := AData;
  FPosX := 0;
  FPosY := 0;
  FScale := 1.0;
  FRotation := 0;
  FAnimationTime := 0;

  // Load texture with appropriate quality based on rarity
  case AData.Rarity of
    crLegendary: FTexture := FRenderer.TextureManager.LoadTexture(AData.TexturePath, tqHigh);
    crRare: FTexture := FRenderer.TextureManager.LoadTexture(AData.TexturePath, tqMedium);
  else
    FTexture := FRenderer.TextureManager.LoadTexture(AData.TexturePath, tqLow);
  end;
end;

destructor TCard.Destroy;
begin
  // Texture is managed by TextureManager, don't free here
  inherited;
end;

procedure TCard.Update(ADeltaTime: Single);
begin
  FAnimationTime := FAnimationTime + ADeltaTime;

  // Add subtle floating animation for selected cards
  if FData.IsSelected then
  begin
    FRotation := Sin(FAnimationTime * 2) * 0.05;
  end
  else
  begin
    FRotation := 0;
  end;
end;

procedure TCard.Render(AGlowIntensity: Single);
var
  Width, Height: Single;
begin
  if not Assigned(FTexture) then Exit;

  // Card dimensions scaled by card scale
  Width := 100 * FScale;
  Height := 150 * FScale;

  // Render the card
  FRenderer.RenderCard(FPosX, FPosY, Width, Height, FTexture, AGlowIntensity);
end;

function TCard.IsPointInside(X, Y: Integer): Boolean;
var
  HalfWidth, HalfHeight: Single;
begin
  HalfWidth := 50 * FScale;
  HalfHeight := 75 * FScale;

  Result := (X >= FPosX - HalfWidth) and (X <= FPosX + HalfWidth) and
            (Y >= FPosY - HalfHeight) and (Y <= FPosY + HalfHeight);
end;

{ TPlayer }

constructor TPlayer.Create(const AName: string);
begin
  inherited Create;
  FName := AName;
  SetLength(FHand, 0);
  SetLength(FBattlefield, 0);
  SetLength(FGraveyard, 0);
  SetLength(FDeck, 0);
  FMana := 0;
  FMaxMana := 0;
  FHealth := 20;
end;

destructor TPlayer.Destroy;
var
  I: Integer;
begin
  // Free all cards
  for I := High(FHand) downto 0 do
    if Assigned(FHand[I]) then FHand[I].Free;
  for I := High(FBattlefield) downto 0 do
    if Assigned(FBattlefield[I]) then FBattlefield[I].Free;
  for I := High(FGraveyard) downto 0 do
    if Assigned(FGraveyard[I]) then FGraveyard[I].Free;
  for I := High(FDeck) downto 0 do
    if Assigned(FDeck[I]) then FDeck[I].Free;

  inherited;
end;

procedure TPlayer.DrawCard;
var
  Card: TCard;
  Idx: Integer;
begin
  if Length(FDeck) = 0 then Exit;

  // Draw top card from deck
  Card := FDeck[High(FDeck)];
  SetLength(FDeck, Length(FDeck) - 1);

  // Add to hand
  Idx := Length(FHand);
  SetLength(FHand, Idx + 1);
  FHand[Idx] := Card;
end;

procedure TPlayer.PlayCard(ACard: TCard; ASlotIndex: Integer);
var
  I, Idx: Integer;
  Found: Boolean;
begin
  if not Assigned(ACard) then Exit;
  if FMana < ACard.Data.Cost then Exit;

  // Find and remove card from hand
  Found := False;
  for I := 0 to High(FHand) do
  begin
    if FHand[I] = ACard then
    begin
      Found := True;
      // Shift remaining cards
      for Idx := I to High(FHand) - 1 do
        FHand[Idx] := FHand[Idx + 1];
      SetLength(FHand, Length(FHand) - 1);
      Break;
    end;
  end;

  if not Found then Exit;

  // Spend mana
  Dec(FMana, ACard.Data.Cost);

  // Add to battlefield
  if ACard.Data.CardType = ctCreature then
  begin
    Idx := Length(FBattlefield);
    SetLength(FBattlefield, Idx + 1);
    FBattlefield[Idx] := ACard;
  end
  else
  begin
    // Spells go to graveyard after resolution
    DiscardCard(ACard);
  end;
end;

procedure TPlayer.DiscardCard(ACard: TCard);
var
  Idx: Integer;
begin
  if not Assigned(ACard) then Exit;

  Idx := Length(FGraveyard);
  SetLength(FGraveyard, Idx + 1);
  FGraveyard[Idx] := ACard;
end;

procedure TPlayer.AddMana(AAmount: Integer);
begin
  Inc(FMana, AAmount);
  if FMana > FMaxMana then
    FMana := FMaxMana;
end;

procedure TPlayer.TakeDamage(AAmount: Integer);
begin
  Dec(FHealth, AAmount);
  if FHealth < 0 then
    FHealth := 0;
end;

{ TGameBoard }

constructor TGameBoard.Create(ARenderer: TDX10Renderer; AWidth, AHeight: Integer);
begin
  inherited Create;
  FRenderer := ARenderer;
  FBoardWidth := AWidth;
  FBoardHeight := AHeight;
  FPlayer1 := TPlayer.Create('Player 1');
  FPlayer2 := TPlayer.Create('Player 2');
  FSelectedCard := nil;
  FCurrentTurn := 1;
end;

destructor TGameBoard.Destroy;
begin
  if Assigned(FPlayer2) then FPlayer2.Free;
  if Assigned(FPlayer1) then FPlayer1.Free;
  inherited;
end;

procedure TGameBoard.Update(ADeltaTime: Single);
var
  I: Integer;
begin
  // Update all player 1 cards
  for I := 0 to High(FPlayer1.Hand) do
    if Assigned(FPlayer1.Hand[I]) then
      FPlayer1.Hand[I].Update(ADeltaTime);

  for I := 0 to High(FPlayer1.Battlefield) do
    if Assigned(FPlayer1.Battlefield[I]) then
      FPlayer1.Battlefield[I].Update(ADeltaTime);

  // Update all player 2 cards
  for I := 0 to High(FPlayer2.Hand) do
    if Assigned(FPlayer2.Hand[I]) then
      FPlayer2.Hand[I].Update(ADeltaTime);

  for I := 0 to High(FPlayer2.Battlefield) do
    if Assigned(FPlayer2.Battlefield[I]) then
      FPlayer2.Battlefield[I].Update(ADeltaTime);

  // Optimize texture memory periodically
  FRenderer.TextureManager.OptimizeMemory;
end;

procedure TGameBoard.Render;
var
  I: Integer;
  CardSpacing: Single;
  StartX, Y: Single;
  GlowIntensity: Single;
begin
  CardSpacing := 120.0;

  // Render Player 1 hand (bottom)
  if Length(FPlayer1.Hand) > 0 then
  begin
    StartX := -(Length(FPlayer1.Hand) * CardSpacing) / 2.0;
    Y := FBoardHeight / 2 - 100;

    for I := 0 to High(FPlayer1.Hand) do
    begin
      if Assigned(FPlayer1.Hand[I]) then
      begin
        FPlayer1.Hand[I].PosX := StartX + (I * CardSpacing);
        FPlayer1.Hand[I].PosY := Y;

        GlowIntensity := 0.0;
        if FPlayer1.Hand[I] = FSelectedCard then
          GlowIntensity := 0.5;

        FPlayer1.Hand[I].Render(GlowIntensity);
      end;
    end;
  end;

  // Render Player 1 battlefield
  if Length(FPlayer1.Battlefield) > 0 then
  begin
    StartX := -(Length(FPlayer1.Battlefield) * CardSpacing) / 2.0;
    Y := 50;

    for I := 0 to High(FPlayer1.Battlefield) do
    begin
      if Assigned(FPlayer1.Battlefield[I]) then
      begin
        FPlayer1.Battlefield[I].PosX := StartX + (I * CardSpacing);
        FPlayer1.Battlefield[I].PosY := Y;
        FPlayer1.Battlefield[I].Scale := 0.8;
        FPlayer1.Battlefield[I].Render(0.0);
      end;
    end;
  end;

  // Render Player 2 hand (top)
  if Length(FPlayer2.Hand) > 0 then
  begin
    StartX := -(Length(FPlayer2.Hand) * CardSpacing) / 2.0;
    Y := -FBoardHeight / 2 + 100;

    for I := 0 to High(FPlayer2.Hand) do
    begin
      if Assigned(FPlayer2.Hand[I]) then
      begin
        FPlayer2.Hand[I].PosX := StartX + (I * CardSpacing);
        FPlayer2.Hand[I].PosY := Y;
        FPlayer2.Hand[I].Render(0.0);
      end;
    end;
  end;

  // Render Player 2 battlefield
  if Length(FPlayer2.Battlefield) > 0 then
  begin
    StartX := -(Length(FPlayer2.Battlefield) * CardSpacing) / 2.0;
    Y := -50;

    for I := 0 to High(FPlayer2.Battlefield) do
    begin
      if Assigned(FPlayer2.Battlefield[I]) then
      begin
        FPlayer2.Battlefield[I].PosX := StartX + (I * CardSpacing);
        FPlayer2.Battlefield[I].PosY := Y;
        FPlayer2.Battlefield[I].Scale := 0.8;
        FPlayer2.Battlefield[I].Render(0.0);
      end;
    end;
  end;
end;

procedure TGameBoard.HandleMouseClick(X, Y: Integer; AButton: Integer);
var
  I: Integer;
  ScreenX, ScreenY: Integer;
begin
  // Convert screen coordinates to game coordinates
  ScreenX := X - (FBoardWidth div 2);
  ScreenY := Y - (FBoardHeight div 2);

  // Check Player 1 hand
  for I := 0 to High(FPlayer1.Hand) do
  begin
    if Assigned(FPlayer1.Hand[I]) and
       FPlayer1.Hand[I].IsPointInside(ScreenX, ScreenY) then
    begin
      FSelectedCard := FPlayer1.Hand[I];
      FPlayer1.Hand[I].Selected := True;
      Exit;
    end;
  end;

  // Deselect if clicked elsewhere
  if Assigned(FSelectedCard) then
  begin
    FSelectedCard.Selected := False;
    FSelectedCard := nil;
  end;
end;

procedure TGameBoard.HandleMouseMove(X, Y: Integer);
begin
  // Update hover effects here
end;

procedure TGameBoard.StartGame;
var
  I: Integer;
begin
  // Initialize players
  FPlayer1.MaxMana := 1;
  FPlayer1.Mana := 1;
  FPlayer2.MaxMana := 1;
  FPlayer2.Mana := 1;

  // Draw starting hands
  for I := 1 to 7 do
  begin
    FPlayer1.DrawCard;
    FPlayer2.DrawCard;
  end;

  FCurrentTurn := 1;
end;

procedure TGameBoard.EndTurn;
begin
  Inc(FCurrentTurn);

  // Switch active player and add mana
  if FCurrentTurn mod 2 = 1 then
  begin
    Inc(FPlayer1.MaxMana);
    FPlayer1.Mana := FPlayer1.MaxMana;
    FPlayer1.DrawCard;
  end
  else
  begin
    Inc(FPlayer2.MaxMana);
    FPlayer2.Mana := FPlayer2.MaxMana;
    FPlayer2.DrawCard;
  end;
end;

{ TEkronCCGGame }

constructor TEkronCCGGame.Create;
begin
  inherited Create;
  FRenderer := nil;
  FGameBoard := nil;
  FWindowHandle := 0;
  FScreenWidth := 0;
  FScreenHeight := 0;
  FGameState := gsMainMenu;
  FRunning := False;
  FLastFrameTime := 0;
  QueryPerformanceFrequency(FFrequency);
end;

destructor TEkronCCGGame.Destroy;
begin
  Shutdown;
  inherited;
end;

function TEkronCCGGame.Initialize(AHwnd: HWND; AWidth, AHeight: Integer): Boolean;
begin
  Result := False;

  FWindowHandle := AHwnd;
  FScreenWidth := AWidth;
  FScreenHeight := AHeight;

  // Create renderer
  FRenderer := TDX10Renderer.Create;
  if not FRenderer.Initialize(AHwnd, AWidth, AHeight, True, False) then
  begin
    WriteLn('Failed to initialize DirectX 10 renderer');
    Exit;
  end;

  WriteLn('DirectX 10 initialized successfully');
  WriteLn('VRAM Budget: ', VRAM_BUDGET div (1024 * 1024), 'MB');

  // Create game board
  FGameBoard := TGameBoard.Create(FRenderer, AWidth, AHeight);

  FGameState := gsInGame;
  FRunning := True;
  QueryPerformanceCounter(FLastFrameTime);

  Result := True;
end;

procedure TEkronCCGGame.Shutdown;
begin
  if Assigned(FGameBoard) then
    FreeAndNil(FGameBoard);

  if Assigned(FRenderer) then
    FreeAndNil(FRenderer);
end;

function TEkronCCGGame.GetDeltaTime: Single;
var
  CurrentTime: Int64;
begin
  QueryPerformanceCounter(CurrentTime);
  Result := (CurrentTime - FLastFrameTime) / FFrequency;
  FLastFrameTime := CurrentTime;
end;

procedure TEkronCCGGame.Run;
var
  Msg: TMsg;
begin
  while FRunning do
  begin
    if PeekMessage(Msg, 0, 0, 0, PM_REMOVE) then
    begin
      if Msg.message = WM_QUIT then
        FRunning := False;
      TranslateMessage(Msg);
      DispatchMessage(Msg);
    end
    else
    begin
      Frame;
    end;
  end;
end;

procedure TEkronCCGGame.Frame;
var
  DeltaTime: Single;
begin
  HandleInput;

  DeltaTime := GetDeltaTime;

  case FGameState of
    gsMainMenu:
      begin
        // Main menu update logic
      end;

    gsInGame:
      begin
        if Assigned(FGameBoard) then
          FGameBoard.Update(DeltaTime);
      end;
  end;

  Render;
end;

procedure TEkronCCGGame.Render;
begin
  if not Assigned(FRenderer) then Exit;

  // Clear scene
  FRenderer.BeginScene(0.1, 0.1, 0.15, 1.0);

  case FGameState of
    gsMainMenu:
      begin
        // Render main menu
      end;

    gsInGame:
      begin
        if Assigned(FGameBoard) then
          FGameBoard.Render;
      end;
  end;

  FRenderer.EndScene;
end;

procedure TEkronCCGGame.HandleInput;
begin
  // Handle keyboard and mouse input
  // This would typically be done through Windows messages
end;

end.
