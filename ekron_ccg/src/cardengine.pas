unit CardEngine;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Graphics, Controls, ExtCtrls, Generics.Collections;

type
  TSuit = (sHearts, sDiamonds, sClubs, sSpades);
  TRank = (r2, r3, r4, r5, r6, r7, r8, r9, r10, rJack, rQueen, rKing, rAce);

  { TCard }
  TCard = class
  private
    FSuit: TSuit;
    FRank: TRank;
    FFaceUp: Boolean;
    FImage: TImage;
  public
    constructor Create(ASuit: TSuit; ARank: TRank);
    destructor Destroy; override;
    function ToString: string; reintroduce;
    function GetValue: Integer; // For games like Blackjack
    property Suit: TSuit read FSuit;
    property Rank: TRank read FRank;
    property FaceUp: Boolean read FFaceUp write FFaceUp;
    property Image: TImage read FImage write FImage;
  end;

  TCardList = specialize TObjectList<TCard>;

  { TDeck }
  TDeck = class
  private
    FCards: TCardList;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Initialize; // Creates standard 52-card deck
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
    function RemoveCard: TCard; // Removes from top
    function RemoveCardAt(Index: Integer): TCard;
    function TopCard: TCard;
    function Count: Integer;
    procedure Clear;
    property Cards: TCardList read FCards;
    property Name: string read FName;
  end;

  { TCardGameEngine }
  TCardGameEngine = class
  private
    FDeck: TDeck;
    FPiles: specialize TObjectList<TCardPile>;
    FParentControl: TWinControl;
  public
    constructor Create(AParent: TWinControl);
    destructor Destroy; override;
    procedure NewGame;
    function CreatePile(const AName: string): TCardPile;
    function GetPile(const AName: string): TCardPile;
    procedure DealCard(FromPile, ToPile: TCardPile; FaceUp: Boolean = True);
    procedure RenderCards; // Call this to update visual positions
    property Deck: TDeck read FDeck;
    property Piles: specialize TObjectList<TCardPile> read FPiles;
  end;

// Public drawing procedure
procedure DrawCard(ACard: TCard);

implementation

const
  CARD_WIDTH = 71;
  CARD_HEIGHT = 96;
  CARD_OVERLAP = 25;

{ TCard }

constructor TCard.Create(ASuit: TSuit; ARank: TRank);
begin
  inherited Create;
  FSuit := ASuit;
  FRank := ARank;
  FFaceUp := False;
  FImage := nil;
end;

destructor TCard.Destroy;
begin
  if Assigned(FImage) then
    FImage.Free;
  inherited Destroy;
end;

function TCard.ToString: string;
const
  SuitNames: array[TSuit] of string = ('Hearts', 'Diamonds', 'Clubs', 'Spades');
  RankNames: array[TRank] of string = ('2', '3', '4', '5', '6', '7', '8', '9', '10', 'Jack', 'Queen', 'King', 'Ace');
begin
  Result := RankNames[FRank] + ' of ' + SuitNames[FSuit];
end;

function TCard.GetValue: Integer;
begin
  case FRank of
    r2..r10: Result := Ord(FRank) + 2;
    rJack, rQueen, rKing: Result := 10;
    rAce: Result := 11; // Can be 1 or 11 in Blackjack
  end;
end;

{ TDeck }

constructor TDeck.Create;
begin
  inherited Create;
  FCards := TCardList.Create(True);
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
      FCards.Add(TCard.Create(s, r));
end;

procedure TDeck.Shuffle;
var
  i, j: Integer;
begin
  Randomize;
  for i := FCards.Count - 1 downto 1 do
  begin
    j := Random(i + 1);
    FCards.Exchange(i, j);
  end;
end;

function TDeck.Draw: TCard;
begin
  Result := nil;
  if FCards.Count > 0 then
  begin
    Result := FCards[FCards.Count - 1];
    FCards.Extract(Result);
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
  FCards := TCardList.Create(False); // Doesn't own cards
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
    Result := FCards[FCards.Count - 1];
    FCards.Extract(Result);
  end;
end;

function TCardPile.RemoveCardAt(Index: Integer): TCard;
begin
  Result := nil;
  if (Index >= 0) and (Index < FCards.Count) then
  begin
    Result := FCards[Index];
    FCards.Extract(Result);
  end;
end;

function TCardPile.TopCard: TCard;
begin
  Result := nil;
  if FCards.Count > 0 then
    Result := FCards[FCards.Count - 1];
end;

function TCardPile.Count: Integer;
begin
  Result := FCards.Count;
end;

procedure TCardPile.Clear;
begin
  FCards.Clear;
end;

{ Drawing procedure }

procedure DrawCard(ACard: TCard);
const
  SuitSymbols: array[TSuit] of string = ('♥', '♦', '♣', '♠');
  RankSymbols: array[TRank] of string = ('2', '3', '4', '5', '6', '7', '8', '9', '10', 'J', 'Q', 'K', 'A');
var
  isRed: Boolean;
begin
  if not Assigned(ACard.Image) then Exit;

  with ACard.Image.Canvas do
  begin
    // Clear background
    Brush.Color := clWhite;
    Brush.Style := bsSolid;
    Pen.Color := clBlack;
    Pen.Width := 2;
    Rectangle(0, 0, CARD_WIDTH, CARD_HEIGHT);

    if ACard.FaceUp then
    begin
      // Determine color
      isRed := (ACard.Suit = sHearts) or (ACard.Suit = sDiamonds);
      if isRed then
        Font.Color := clRed
      else
        Font.Color := clBlack;

      Font.Size := 12;
      Font.Style := [fsBold];

      // Draw rank and suit
      TextOut(5, 5, RankSymbols[ACard.Rank]);
      TextOut(5, 25, SuitSymbols[ACard.Suit]);

      // Draw in bottom right (upside down)
      TextOut(CARD_WIDTH - 20, CARD_HEIGHT - 35, RankSymbols[ACard.Rank]);
      TextOut(CARD_WIDTH - 20, CARD_HEIGHT - 20, SuitSymbols[ACard.Suit]);

      // Draw large suit symbol in center
      Font.Size := 24;
      TextOut(CARD_WIDTH div 2 - 10, CARD_HEIGHT div 2 - 15, SuitSymbols[ACard.Suit]);
    end
    else
    begin
      // Draw card back
      Brush.Color := clNavy;
      Rectangle(5, 5, CARD_WIDTH - 5, CARD_HEIGHT - 5);

      Pen.Color := clWhite;
      Pen.Width := 2;
      MoveTo(10, 10);
      LineTo(CARD_WIDTH - 10, CARD_HEIGHT - 10);
      MoveTo(CARD_WIDTH - 10, 10);
      LineTo(10, CARD_HEIGHT - 10);
    end;
  end;
end;

{ TCardGameEngine }

constructor TCardGameEngine.Create(AParent: TWinControl);
begin
  inherited Create;
  FParentControl := AParent;
  FDeck := TDeck.Create;
  FPiles := specialize TObjectList<TCardPile>.Create(True);
end;

destructor TCardGameEngine.Destroy;
begin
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
  pile: TCardPile;
begin
  Result := nil;
  for pile in FPiles do
    if pile.Name = AName then
    begin
      Result := pile;
      Break;
    end;
end;

procedure TCardGameEngine.DealCard(FromPile, ToPile: TCardPile; FaceUp: Boolean);
var
  card: TCard;
begin
  card := FromPile.RemoveCard;
  if Assigned(card) then
  begin
    card.FaceUp := FaceUp;
    ToPile.AddCard(card);
  end;
end;

procedure TCardGameEngine.RenderCards;
var
  pile: TCardPile;
  card: TCard;
  i, x, y: Integer;
begin
  // This is a basic rendering example
  // You'll customize positioning based on your game layout
  x := 10;
  for pile in FPiles do
  begin
    y := 10;
    for i := 0 to pile.Count - 1 do
    begin
      card := pile.Cards[i];
      if not Assigned(card.Image) then
      begin
        card.Image := TImage.Create(FParentControl);
        card.Image.Parent := FParentControl;
        card.Image.Width := CARD_WIDTH;
        card.Image.Height := CARD_HEIGHT;
      end;

      card.Image.Left := x;
      card.Image.Top := y;
      card.Image.Visible := True;

      // Draw card face or back
      DrawCard(card);

      y := y + CARD_OVERLAP;
    end;
    x := x + CARD_WIDTH + 10;
  end;
end;

end.
