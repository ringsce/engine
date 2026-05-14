unit GameRenderer;

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, SDL2, SDL2_image, SDL2_ttf, Math,
  CardEngine, SDLEffects;

const
  CARD_WIDTH  = 71;  // Standard playing card width (in the texture atlas)
  CARD_HEIGHT = 96;  // Standard playing card height (in the texture atlas)

type
  { Helper for SDL Textures }
  PTexture = PSDL_Texture;

  { TGameRenderer Class }
  TGameRenderer = class(TObject)
  private
    FRenderer: PSDL_Renderer;
    FWindowWidth: Integer;
    FWindowHeight: Integer;
    FCardTexture: PTexture; // Texture Atlas for all cards
    FFont: PTTF_Font;
    FEngine: TCardGameEngine;
    FEffects: TSDLEffects;

    { Rendering Helper Methods }
    procedure RenderText(Text: String; X, Y: Integer; Color: TSDL_Color);
    procedure RenderCardSprite(CardSourceRect: TSDL_Rect; DestinationRect: TSDL_Rect);
    procedure RenderCard(ACard: TCard; X, Y: Integer);
    procedure RenderPile(APile: TCardPile; StartX, StartY: Integer; const PileLabel: string);
    function GetCardSourceRect(ACard: TCard): TSDL_Rect;
    function CalculateScore(APile: TCardPile): Integer;

  public
    constructor Create(ARenderer: PSDL_Renderer; AWidth, AHeight: Integer; AEngine: TCardGameEngine);
    destructor Destroy; override;

    { Asset Management }
    procedure LoadAssets;
    procedure UnloadAssets;

    { Main Rendering Loop }
    procedure Render;

    { Public property to access effects }
    property Effects: TSDLEffects read FEffects;
  end;

implementation

{ TGameRenderer }

constructor TGameRenderer.Create(ARenderer: PSDL_Renderer; AWidth, AHeight: Integer; AEngine: TCardGameEngine);
begin
  FRenderer := ARenderer;
  FWindowWidth := AWidth;
  FWindowHeight := AHeight;
  FEngine := AEngine;
  FEffects := TSDLEffects.Create;
end;

destructor TGameRenderer.Destroy;
begin
  UnloadAssets;
  FEffects.Free;
  inherited Destroy;
end;

procedure TGameRenderer.UnloadAssets;
begin
  if FCardTexture <> nil then
    SDL_DestroyTexture(FCardTexture);
  if FFont <> nil then
    TTF_CloseFont(FFont);
end;

procedure TGameRenderer.LoadAssets;
begin
  UnloadAssets; // Ensure cleanup if called multiple times

  // --- Load Card Texture Atlas ---
  // Assumes a single image 'cards.png' with 13 ranks x 4 suits (plus a back)
  FCardTexture := IMG_LoadTexture(FRenderer, 'assets/cards.png');
  if FCardTexture = nil then
    WriteLn('Failed to load card texture: ', IMG_GetError());

  // --- Load Font ---
  FFont := TTF_OpenFont('assets/font.ttf', 24); // Load a font at size 24
  if FFont = nil then
    WriteLn('Failed to load font: ', TTF_GetError());

  WriteLn('Assets loaded successfully.');
end;

function TGameRenderer.GetCardSourceRect(ACard: TCard): TSDL_Rect;
var
  SuitIndex, RankIndex: Integer;
begin
  // Map Suit and Rank to coordinates on the texture atlas (0-indexed)
  // CardEngine uses: TSuit = (sHearts, sDiamonds, sClubs, sSpades)
  // TRank = (r2, r3, r4, r5, r6, r7, r8, r9, r10, rJack, rQueen, rKing, rAce)
  SuitIndex := Ord(ACard.Suit); // 0=Hearts, 1=Diamonds, 2=Clubs, 3=Spades
  RankIndex := Ord(ACard.Rank); // 0=2, 1=3, ..., 12=Ace

  // Assuming the card texture atlas is organized as:
  // Row 0: Hearts (2-A)
  // Row 1: Diamonds (2-A)
  // Row 2: Clubs (2-A)
  // Row 3: Spades (2-A)
  // Last Column: Card Back

  Result.w := CARD_WIDTH;
  Result.h := CARD_HEIGHT;
  Result.x := RankIndex * CARD_WIDTH;
  Result.y := SuitIndex * CARD_HEIGHT;

  if not ACard.FaceUp then
  begin
    // Load the card back texture source (assumed to be on the far right)
    // Assuming 13 cards per row, the back is at index 13
    Result.x := 13 * CARD_WIDTH;
    Result.y := 0; // Or wherever the back texture is placed
  end;
end;

procedure TGameRenderer.RenderCardSprite(CardSourceRect: TSDL_Rect; DestinationRect: TSDL_Rect);
begin
  if FCardTexture <> nil then
    SDL_RenderCopy(FRenderer, FCardTexture, @CardSourceRect, @DestinationRect);
end;

procedure TGameRenderer.RenderCard(ACard: TCard; X, Y: Integer);
var
  SourceRect, DestRect: TSDL_Rect;
begin
  SourceRect := GetCardSourceRect(ACard);

  DestRect.x := X;
  DestRect.y := Y;
  DestRect.w := CARD_WIDTH;
  DestRect.h := CARD_HEIGHT;

  RenderCardSprite(SourceRect, DestRect);
end;

procedure TGameRenderer.RenderText(Text: String; X, Y: Integer; Color: TSDL_Color);
var
  Surface: PSDL_Surface;
  Texture: PSDL_Texture;
  TextRect: TSDL_Rect;
begin
  if FFont = nil then Exit;

  // Render text to a surface
  Surface := TTF_RenderUTF8_Solid(FFont, PChar(Text), Color);
  if Surface = nil then
  begin
    WriteLn('TTF_RenderUTF8_Solid failed: ', TTF_GetError());
    Exit;
  end;

  // Convert surface to texture
  Texture := SDL_CreateTextureFromSurface(FRenderer, Surface);
  if Texture = nil then
  begin
    WriteLn('SDL_CreateTextureFromSurface failed: ', SDL_GetError());
    SDL_FreeSurface(Surface);
    Exit;
  end;

  // Set destination rectangle
  TextRect.x := X;
  TextRect.y := Y;
  TextRect.w := Surface^.w;
  TextRect.h := Surface^.h;

  // Render texture and clean up
  SDL_RenderCopy(FRenderer, Texture, nil, @TextRect);
  SDL_DestroyTexture(Texture);
  SDL_FreeSurface(Surface);
end;

function TGameRenderer.CalculateScore(APile: TCardPile): Integer;
var
  i: Integer;
  Card: TCard;
  AceCount: Integer;
begin
  Result := 0;
  AceCount := 0;

  if APile = nil then Exit;

  // Calculate initial score (only count face-up cards)
  for i := 0 to APile.Count - 1 do
  begin
    Card := APile.Cards[i];
    if Card.FaceUp then
    begin
      Result := Result + Card.GetValue;
      if Card.Rank = rAce then
        Inc(AceCount);
    end;
  end;

  // Adjust for Aces (count as 1 instead of 11 if bust)
  while (Result > 21) and (AceCount > 0) do
  begin
    Result := Result - 10;
    Dec(AceCount);
  end;
end;

procedure TGameRenderer.RenderPile(APile: TCardPile; StartX, StartY: Integer; const PileLabel: string);
var
  i, x, y: Integer;
  Card: TCard;
  White: TSDL_Color = (r: 255; g: 255; b: 255; a: 255);
begin
  if APile = nil then Exit;

  // Render pile label and score
  RenderText(PileLabel + ' Score: ' + IntToStr(CalculateScore(APile)), StartX, StartY, White);

  // Render cards
  for i := 0 to APile.Count - 1 do
  begin
    Card := APile.Cards[i];

    // Check if there's an animation for this card
    if not FEffects.GetAnimatedPositionByHandIndex(i, x, y) then
    begin
      // No animation, use static position
      x := StartX + i * (CARD_WIDTH + 10);
      y := StartY + 30;
    end;

    RenderCard(Card, x, y);
  end;
end;

procedure TGameRenderer.Render;
var
  DealerPile, PlayerPile: TCardPile;
  White: TSDL_Color = (r: 255; g: 255; b: 255; a: 255);
  Green: TSDL_Color = (r: 0; g: 255; b: 0; a: 255);
begin
  // Get piles from engine (assuming standard pile names)
  // You may need to adjust these names based on how you create piles in your game
  DealerPile := FEngine.GetPile('Dealer');
  PlayerPile := FEngine.GetPile('Player');

  // --- Dealer Hand Rendering (Top of Screen) ---
  if DealerPile <> nil then
    RenderPile(DealerPile, 50, 50, 'Dealer')
  else
    RenderText('Dealer: No cards', 50, 50, White);

  // --- Player Hand Rendering (Bottom of Screen) ---
  if PlayerPile <> nil then
    RenderPile(PlayerPile, 50, FWindowHeight - 150, 'Player')
  else
    RenderText('Player: No cards', 50, FWindowHeight - 150, White);

  // --- Game Status Text ---
  RenderText('Cards in deck: ' + IntToStr(FEngine.Deck.CardsRemaining), 50, FWindowHeight div 2, Green);

  // --- Simple UI Buttons ---
  RenderText('[N] New Game', 50, FWindowHeight - 30, White);
  RenderText('[H] Hit', FWindowWidth - 200, FWindowHeight - 30, White);
  RenderText('[S] Stand', FWindowWidth - 100, FWindowHeight - 30, White);
end;

end.
