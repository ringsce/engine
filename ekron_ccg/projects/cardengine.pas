unit CardEngine;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils
  {$IFDEF USE_SDL2}
  , sdl2, sdl2_image, sdl2_ttf, Generics.Collections
  {$ELSE}
  , Contnrs
  {$ENDIF}
  ;

type
  TSuit = (sHearts, sDiamonds, sClubs, sSpades);
  TRank = (r2, r3, r4, r5, r6, r7, r8, r9, r10, rJack, rQueen, rKing, rAce);

  { TCard }
  TCard = class
  private
    FSuit: TSuit;
    FRank: TRank;
    FFaceUp: Boolean;
    {$IFDEF USE_SDL2}
    FTexture: PSDL_Texture;
    FBackTexture: PSDL_Texture;
    FWidth: Integer;
    FHeight: Integer;
    {$ENDIF}
  public
    constructor Create(ASuit: TSuit; ARank: TRank{$IFDEF USE_SDL2}; AWidth, AHeight: Integer{$ENDIF});
    destructor Destroy; override;
    function ToString: string; reintroduce;
    function GetValue: Integer;
    {$IFDEF USE_SDL2}
    procedure EnsureTextures(ARenderer: PSDL_Renderer; AFont: PTTF_Font; ABackTexture: PSDL_Texture);
    procedure Render(ARenderer: PSDL_Renderer; AX, AY: Integer);
    property Texture: PSDL_Texture read FTexture;
    property BackTexture: PSDL_Texture read FBackTexture write FBackTexture;
    {$ENDIF}
    property Suit: TSuit read FSuit;
    property Rank: TRank read FRank;
    property FaceUp: Boolean read FFaceUp write FFaceUp;
  end;

  {$IFDEF USE_SDL2}
  TCardList = specialize TObjectList<TCard>;
  {$ELSE}
  TCardList = class(TObjectList)
  private
    function GetCard(Index: Integer): TCard;
  public
    property Cards[Index: Integer]: TCard read GetCard; default;
  end;
  {$ENDIF}

  { TDeck }
  TDeck = class
  private
    FCards: TCardList;
    {$IFDEF USE_SDL2}
    FCardWidth: Integer;
    FCardHeight: Integer;
    {$ENDIF}
  public
    constructor Create{$IFDEF USE_SDL2}(AWidth, AHeight: Integer){$ENDIF};
    destructor Destroy; override;
    procedure Initialize;
    procedure Shuffle;
    function Draw: TCard;
    function CardsRemaining: Integer;
    procedure Reset;
    property Cards: TCardList read FCards;
  end;

  { TCardPile }
  TCardPile = class
  private
    FCards: TCardList;
    FName: string;
  public
    constructor Create(const AName: string);
    destructor Destroy; override;
    procedure AddCard(ACard: TCard);
    function RemoveCard: TCard;
    function RemoveCardAt(Index: Integer): TCard;
    function TopCard: TCard;
    function Count: Integer;
    function GetScore: Integer;
    function GetCard(Index: Integer): TCard;
    function GetCardCount: Integer;
    procedure Clear;
    property Cards: TCardList read FCards;
    property Name: string read FName;
  end;

  { Type alias for clarity - TCardHand is just a TCardPile }
  TCardHand = TCardPile;

  { TCardGameEngine }
  TCardGameEngine = class
  private
    FDeck: TDeck;
    {$IFDEF USE_SDL2}
    FPiles: specialize TObjectList<TCardPile>;
    FRenderer: PSDL_Renderer;
    FFont: PTTF_Font;
    FCardWidth: Integer;
    FCardHeight: Integer;
    FBackTexture: PSDL_Texture;
    {$ELSE}
    FPiles: TObjectList;
    {$ENDIF}
  public
    constructor Create({$IFDEF USE_SDL2}ARenderer: PSDL_Renderer; AFont: PTTF_Font; ACardWidth: Integer = 71; ACardHeight: Integer = 96{$ELSE}AOwner: TComponent{$ENDIF});
    destructor Destroy; override;
    procedure NewGame;
    function CreatePile(const AName: string): TCardPile;
    function GetPile(const AName: string): TCardPile;
    procedure DealCard(FromPile, ToPile: TCardPile; FaceUp: Boolean = True);
    function GetDealerHand: TCardHand;
    function GetPlayerHand: TCardHand;
    {$IFDEF USE_SDL2}
    procedure RenderCards;
    {$ENDIF}
    property Deck: TDeck read FDeck;
    {$IFDEF USE_SDL2}
    property Piles: specialize TObjectList<TCardPile> read FPiles;
    {$ELSE}
    property Piles: TObjectList read FPiles;
    {$ENDIF}
  end;

{$IFDEF USE_SDL2}
function CreateBackTexture(ARenderer: PSDL_Renderer; AWidth, AHeight: Integer): PSDL_Texture;
{$ENDIF}

implementation

const
  CARD_WIDTH_DEFAULT = 71;
  CARD_HEIGHT_DEFAULT = 96;
  CARD_OVERLAP = 25;

const
  SuitSymbols: array[TSuit] of string = ('♥', '♦', '♣', '♠');
  RankSymbols: array[TRank] of string = ('2', '3', '4', '5', '6', '7', '8', '9', '10', 'J', 'Q', 'K', 'A');
  SuitNames: array[TSuit] of string = ('Hearts', 'Diamonds', 'Clubs', 'Spades');

{$IFDEF USE_SDL2}
{$I cardengine_sdl2.inc}
{$ENDIF}

{ TCard }

constructor TCard.Create(ASuit: TSuit; ARank: TRank{$IFDEF USE_SDL2}; AWidth, AHeight: Integer{$ENDIF});
begin
  inherited Create;
  FSuit := ASuit;
  FRank := ARank;
  FFaceUp := False;
  {$IFDEF USE_SDL2}
  FTexture := nil;
  FBackTexture := nil;
  FWidth := AWidth;
  FHeight := AHeight;
  {$ENDIF}
end;

destructor TCard.Destroy;
begin
  {$IFDEF USE_SDL2}
  if Assigned(FTexture) then
    SDL_DestroyTexture(FTexture);
  {$ENDIF}
  inherited Destroy;
end;

function TCard.ToString: string;
begin
  Result := RankSymbols[FRank] + ' of ' + SuitNames[FSuit];
end;

function TCard.GetValue: Integer;
begin
  case FRank of
    r2..r10: Result := Ord(FRank) + 2;
    rJack, rQueen, rKing: Result := 10;
    rAce: Result := 11;
  else
    Result := 0;
  end;
end;

{$IFNDEF USE_SDL2}
{ TCardList - LCL version }

function TCardList.GetCard(Index: Integer): TCard;
begin
  Result := TCard(Items[Index]);
end;

{$ENDIF}

{ TDeck }

constructor TDeck.Create{$IFDEF USE_SDL2}(AWidth, AHeight: Integer){$ENDIF};
begin
  inherited Create;
  {$IFDEF USE_SDL2}
  FCardWidth := AWidth;
  FCardHeight := AHeight;
  FCards := TCardList.Create(True);
  {$ELSE}
  FCards := TCardList.Create;
  FCards.OwnsObjects := True;
  {$ENDIF}
end;

destructor TDeck.Destroy;
begin
  FCards.Free;
  inherited Destroy;
end;

procedure TDeck.Initialize;
var
  s: TSuit;
  r: TRank;
begin
  FCards.Clear;
  for s := Low(TSuit) to High(TSuit) do
    for r := Low(TRank) to High(TRank) do
      {$IFDEF USE_SDL2}
      FCards.Add(TCard.Create(s, r, FCardWidth, FCardHeight));
      {$ELSE}
      FCards.Add(TCard.Create(s, r));
      {$ENDIF}
end;

procedure TDeck.Shuffle;
var
  i, j: Integer;
begin
  Randomize;
  for i := FCards.Count - 1 downto 1 do
  begin
    j := Random(i + 1);
    {$IFDEF USE_SDL2}
    FCards.Exchange(i, j);
    {$ELSE}
    FCards.Exchange(i, j);
    {$ENDIF}
  end;
end;

function TDeck.Draw: TCard;
begin
  Result := nil;
  if FCards.Count > 0 then
  begin
    {$IFDEF USE_SDL2}
    Result := FCards[FCards.Count - 1];
    FCards.Extract(Result);
    {$ELSE}
    Result := TCard(FCards[FCards.Count - 1]);
    FCards.Extract(Result);
    {$ENDIF}
  end;
end;

function TDeck.CardsRemaining: Integer;
begin
  Result := FCards.Count;
end;

procedure TDeck.Reset;
begin
  FCards.Clear;
  Initialize;
end;

{ TCardPile }

constructor TCardPile.Create(const AName: string);
begin
  inherited Create;
  {$IFDEF USE_SDL2}
  FCards := TCardList.Create(False);
  {$ELSE}
  FCards := TCardList.Create;
  FCards.OwnsObjects := False;
  {$ENDIF}
  FName := AName;
end;

destructor TCardPile.Destroy;
begin
  FCards.Free;
  inherited Destroy;
end;

procedure TCardPile.AddCard(ACard: TCard);
begin
  FCards.Add(ACard);
end;

function TCardPile.RemoveCard: TCard;
begin
  Result := nil;
  if FCards.Count > 0 then
  begin
    {$IFDEF USE_SDL2}
    Result := FCards[FCards.Count - 1];
    FCards.Extract(Result);
    {$ELSE}
    Result := TCard(FCards[FCards.Count - 1]);
    FCards.Extract(Result);
    {$ENDIF}
  end;
end;

function TCardPile.RemoveCardAt(Index: Integer): TCard;
begin
  Result := nil;
  if (Index >= 0) and (Index < FCards.Count) then
  begin
    {$IFDEF USE_SDL2}
    Result := FCards[Index];
    FCards.Extract(Result);
    {$ELSE}
    Result := TCard(FCards[Index]);
    FCards.Extract(Result);
    {$ENDIF}
  end;
end;

function TCardPile.TopCard: TCard;
begin
  Result := nil;
  if FCards.Count > 0 then
    {$IFDEF USE_SDL2}
    Result := FCards[FCards.Count - 1];
    {$ELSE}
    Result := TCard(FCards[FCards.Count - 1]);
    {$ENDIF}
end;

function TCardPile.Count: Integer;
begin
  Result := FCards.Count;
end;

function TCardPile.GetScore: Integer;
var
  i: Integer;
  Card: TCard;
  AceCount: Integer;
begin
  Result := 0;
  AceCount := 0;

  // Calculate initial score (only count face-up cards)
  for i := 0 to FCards.Count - 1 do
  begin
    {$IFDEF USE_SDL2}
    Card := FCards[i];
    {$ELSE}
    Card := TCard(FCards[i]);
    {$ENDIF}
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

function TCardPile.GetCard(Index: Integer): TCard;
begin
  Result := nil;
  if (Index >= 0) and (Index < FCards.Count) then
  begin
    {$IFDEF USE_SDL2}
    Result := FCards[Index];
    {$ELSE}
    Result := TCard(FCards[Index]);
    {$ENDIF}
  end;
end;

function TCardPile.GetCardCount: Integer;
begin
  Result := FCards.Count;
end;

procedure TCardPile.Clear;
begin
  FCards.Clear;
end;

{ TCardGameEngine }

constructor TCardGameEngine.Create({$IFDEF USE_SDL2}ARenderer: PSDL_Renderer; AFont: PTTF_Font; ACardWidth: Integer; ACardHeight: Integer{$ELSE}AOwner: TComponent{$ENDIF});
begin
  inherited Create;
  {$IFDEF USE_SDL2}
  FRenderer := ARenderer;
  FFont := AFont;
  FCardWidth := ACardWidth;
  FCardHeight := ACardHeight;
  FDeck := TDeck.Create(FCardWidth, FCardHeight);
  FPiles := specialize TObjectList<TCardPile>.Create(True);
  FBackTexture := CreateBackTexture(FRenderer, FCardWidth, FCardHeight);
  {$ELSE}
  FDeck := TDeck.Create;
  FPiles := TObjectList.Create(True);
  {$ENDIF}
end;

destructor TCardGameEngine.Destroy;
begin
  {$IFDEF USE_SDL2}
  if Assigned(FBackTexture) then
    SDL_DestroyTexture(FBackTexture);
  {$ENDIF}
  FPiles.Free;
  FDeck.Free;
  inherited Destroy;
end;

procedure TCardGameEngine.NewGame;
begin
  FPiles.Clear;
  FDeck.Reset;
  FDeck.Shuffle;
end;

function TCardGameEngine.CreatePile(const AName: string): TCardPile;
begin
  Result := TCardPile.Create(AName);
  FPiles.Add(Result);
end;

function TCardGameEngine.GetPile(const AName: string): TCardPile;
var
  {$IFDEF USE_SDL2}
  pile: TCardPile;
  {$ELSE}
  i: Integer;
  {$ENDIF}
begin
  Result := nil;
  {$IFDEF USE_SDL2}
  for pile in FPiles do
    if pile.Name = AName then
    begin
      Result := pile;
      Break;
    end;
  {$ELSE}
  for i := 0 to FPiles.Count - 1 do
    if TCardPile(FPiles[i]).Name = AName then
    begin
      Result := TCardPile(FPiles[i]);
      Break;
    end;
  {$ENDIF}
end;

function TCardGameEngine.GetDealerHand: TCardHand;
begin
  Result := GetPile('Dealer');
end;

function TCardGameEngine.GetPlayerHand: TCardHand;
begin
  Result := GetPile('Player');
end;

procedure TCardGameEngine.DealCard(FromPile, ToPile: TCardPile; FaceUp: Boolean);
var
  card: TCard;
begin
  if (FromPile = nil) or (ToPile = nil) then Exit;
  card := FromPile.RemoveCard;
  if Assigned(card) then
  begin
    card.FaceUp := FaceUp;
    ToPile.AddCard(card);
  end;
end;

end.
