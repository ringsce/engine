unit MainForm;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, StdCtrls, ExtCtrls,
  CardEngine;

type

  { TfrmBlackjack }

  TfrmBlackjack = class(TForm)
    btnNewGame: TButton;
    btnHit: TButton;
    btnStand: TButton;
    lblPlayerScore: TLabel;
    lblDealerScore: TLabel;
    lblMessage: TLabel;
    pnlGameArea: TPanel;
    pnlControls: TPanel;
    pnlStats: TPanel;
    procedure btnNewGameClick(Sender: TObject);
    procedure btnHitClick(Sender: TObject);
    procedure btnStandClick(Sender: TObject);
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
  private
    FEngine: TCardGameEngine;
    FDeckPile: TCardPile;
    FPlayerPile: TCardPile;
    FDealerPile: TCardPile;
    FGameOver: Boolean;
    procedure StartNewGame;
    procedure DealInitialCards;
    procedure PlayerHit;
    procedure PlayerStand;
    procedure DealerPlay;
    function CalculateScore(Pile: TCardPile): Integer;
    procedure UpdateScores(RevealDealer: Boolean = False);
    procedure CheckForBlackjack;
    procedure EndGame(const Message: string);
    procedure RenderGame;
  end;

var
  frmBlackjack: TfrmBlackjack;

// Forward declaration
procedure DrawCardCustom(ACard: TCard);

implementation

{$R *.lfm}

const
  CARD_WIDTH = 71;
  CARD_HEIGHT = 96;
  CARD_SPACING = 80;
  DEALER_Y = 20;
  PLAYER_Y = 180;

{ TfrmBlackjack }

procedure TfrmBlackjack.FormCreate(Sender: TObject);
begin
  // Initialize game engine
  FEngine := TCardGameEngine.Create(pnlGameArea);

  // Setup form
  Caption := 'Blackjack Game';
  Width := 800;
  Height := 500;
  Position := poScreenCenter;

  // Setup panels
  pnlGameArea.Align := alClient;
  pnlGameArea.Color := clGreen;
  pnlGameArea.BevelOuter := bvNone;

  pnlControls.Align := alBottom;
  pnlControls.Height := 60;
  pnlControls.BevelOuter := bvNone;

  pnlStats.Align := alTop;
  pnlStats.Height := 50;
  pnlStats.BevelOuter := bvNone;

  // Setup buttons
  btnNewGame.Caption := 'New Game';
  btnNewGame.Width := 100;
  btnNewGame.Height := 35;
  btnNewGame.Left := 10;
  btnNewGame.Top := 12;

  btnHit.Caption := 'Hit';
  btnHit.Width := 100;
  btnHit.Height := 35;
  btnHit.Left := 120;
  btnHit.Top := 12;
  btnHit.Enabled := False;

  btnStand.Caption := 'Stand';
  btnStand.Width := 100;
  btnStand.Height := 35;
  btnStand.Left := 230;
  btnStand.Top := 12;
  btnStand.Enabled := False;

  // Setup labels
  lblDealerScore.Caption := 'Dealer: 0';
  lblDealerScore.Left := 10;
  lblDealerScore.Top := 10;
  lblDealerScore.Font.Size := 12;
  lblDealerScore.Font.Style := [fsBold];

  lblPlayerScore.Caption := 'Player: 0';
  lblPlayerScore.Left := 10;
  lblPlayerScore.Top := 30;
  lblPlayerScore.Font.Size := 12;
  lblPlayerScore.Font.Style := [fsBold];

  lblMessage.Caption := 'Click "New Game" to start';
  lblMessage.Left := 200;
  lblMessage.Top := 20;
  lblMessage.Font.Size := 14;
  lblMessage.Font.Style := [fsBold];
  lblMessage.Font.Color := clNavy;

  FGameOver := True;
end;

procedure TfrmBlackjack.FormDestroy(Sender: TObject);
begin
  FEngine.Free;
end;

procedure TfrmBlackjack.btnNewGameClick(Sender: TObject);
begin
  StartNewGame;
end;

procedure TfrmBlackjack.btnHitClick(Sender: TObject);
begin
  PlayerHit;
end;

procedure TfrmBlackjack.btnStandClick(Sender: TObject);
begin
  PlayerStand;
end;

procedure TfrmBlackjack.StartNewGame;
begin
  // Clear previous game
  pnlGameArea.DestroyComponents;

  // Initialize engine
  FEngine.NewGame;

  // Create piles
  FDeckPile := FEngine.CreatePile('Deck');
  FPlayerPile := FEngine.CreatePile('Player');
  FDealerPile := FEngine.CreatePile('Dealer');

  // Add all cards to deck pile
  while FEngine.Deck.CardsRemaining > 0 do
    FDeckPile.AddCard(FEngine.Deck.Draw);

  // Deal initial cards
  DealInitialCards;

  // Reset game state
  FGameOver := False;
  btnHit.Enabled := True;
  btnStand.Enabled := True;
  lblMessage.Caption := 'Your turn! Hit or Stand?';

  // Check for immediate blackjack
  CheckForBlackjack;

  // Render game
  RenderGame;
end;

procedure TfrmBlackjack.DealInitialCards;
begin
  // Deal 2 cards to player (both face up)
  FEngine.DealCard(FDeckPile, FPlayerPile, True);
  FEngine.DealCard(FDeckPile, FPlayerPile, True);

  // Deal 2 cards to dealer (first face up, second face down)
  FEngine.DealCard(FDeckPile, FDealerPile, True);
  FEngine.DealCard(FDeckPile, FDealerPile, False);

  UpdateScores(False);
end;

procedure TfrmBlackjack.PlayerHit;
var
  score: Integer;
begin
  if FGameOver then Exit;

  // Deal one card to player
  FEngine.DealCard(FDeckPile, FPlayerPile, True);
  RenderGame;

  // Check if player busts
  score := CalculateScore(FPlayerPile);
  if score > 21 then
  begin
    EndGame('Bust! You lose.');
  end
  else if score = 21 then
  begin
    PlayerStand; // Automatically stand on 21
  end;
end;

procedure TfrmBlackjack.PlayerStand;
begin
  if FGameOver then Exit;

  btnHit.Enabled := False;
  btnStand.Enabled := False;

  // Reveal dealer's hidden card
  if FDealerPile.Count > 1 then
    FDealerPile.Cards[1].FaceUp := True;

  UpdateScores(True);
  RenderGame;

  // Dealer plays
  DealerPlay;
end;

procedure TfrmBlackjack.DealerPlay;
var
  dealerScore, playerScore: Integer;
begin
  UpdateScores(True);
  Application.ProcessMessages;
  Sleep(500);

  // Dealer must hit on 16 or less, stand on 17 or more
  dealerScore := CalculateScore(FDealerPile);
  while dealerScore < 17 do
  begin
    FEngine.DealCard(FDeckPile, FDealerPile, True);
    RenderGame;
    UpdateScores(True);
    Application.ProcessMessages;
    Sleep(500);
    dealerScore := CalculateScore(FDealerPile);
  end;

  // Determine winner
  playerScore := CalculateScore(FPlayerPile);

  if dealerScore > 21 then
    EndGame('Dealer busts! You win!')
  else if dealerScore > playerScore then
    EndGame('Dealer wins!')
  else if playerScore > dealerScore then
    EndGame('You win!')
  else
    EndGame('Push (tie)!');
end;

function TfrmBlackjack.CalculateScore(Pile: TCardPile): Integer;
var
  i, aces: Integer;
  card: TCard;
begin
  Result := 0;
  aces := 0;

  for i := 0 to Pile.Count - 1 do
  begin
    card := Pile.Cards[i];
    if card.Rank = rAce then
    begin
      Inc(aces);
      Result := Result + 11;
    end
    else
      Result := Result + card.GetValue;
  end;

  // Adjust for aces if busting
  while (Result > 21) and (aces > 0) do
  begin
    Result := Result - 10;
    Dec(aces);
  end;
end;

procedure TfrmBlackjack.UpdateScores(RevealDealer: Boolean);
var
  playerScore, dealerScore: Integer;
begin
  playerScore := CalculateScore(FPlayerPile);
  lblPlayerScore.Caption := 'Player: ' + IntToStr(playerScore);

  if RevealDealer then
  begin
    dealerScore := CalculateScore(FDealerPile);
    lblDealerScore.Caption := 'Dealer: ' + IntToStr(dealerScore);
  end
  else
  begin
    // Only show first card value
    if FDealerPile.Count > 0 then
      lblDealerScore.Caption := 'Dealer: ' + IntToStr(FDealerPile.Cards[0].GetValue) + ' + ?'
    else
      lblDealerScore.Caption := 'Dealer: 0';
  end;
end;

procedure TfrmBlackjack.CheckForBlackjack;
var
  playerScore: Integer;
begin
  playerScore := CalculateScore(FPlayerPile);
  if (playerScore = 21) and (FPlayerPile.Count = 2) then
  begin
    // Reveal dealer's card
    if FDealerPile.Count > 1 then
      FDealerPile.Cards[1].FaceUp := True;

    UpdateScores(True);
    RenderGame;

    if CalculateScore(FDealerPile) = 21 then
      EndGame('Both have Blackjack! Push.')
    else
      EndGame('Blackjack! You win!');
  end;
end;

procedure TfrmBlackjack.EndGame(const Message: string);
begin
  FGameOver := True;
  btnHit.Enabled := False;
  btnStand.Enabled := False;
  lblMessage.Caption := Message;
end;

procedure TfrmBlackjack.RenderGame;
var
  i: Integer;
  card: TCard;
  dealerCardVisible: Boolean;
begin
  // Render dealer's cards
  for i := 0 to FDealerPile.Count - 1 do
  begin
    card := FDealerPile.Cards[i];

    if not Assigned(card.Image) then
    begin
      card.Image := TImage.Create(pnlGameArea);
      card.Image.Parent := pnlGameArea;
      card.Image.Width := CARD_WIDTH;
      card.Image.Height := CARD_HEIGHT;
    end;

    card.Image.Left := 50 + (i * CARD_SPACING);
    card.Image.Top := DEALER_Y;
    card.Image.Visible := True;

    DrawCardCustom(card);
  end;

  // Render player's cards
  for i := 0 to FPlayerPile.Count - 1 do
  begin
    card := FPlayerPile.Cards[i];

    if not Assigned(card.Image) then
    begin
      card.Image := TImage.Create(pnlGameArea);
      card.Image.Parent := pnlGameArea;
      card.Image.Width := CARD_WIDTH;
      card.Image.Height := CARD_HEIGHT;
    end;

    card.Image.Left := 50 + (i * CARD_SPACING);
    card.Image.Top := PLAYER_Y;
    card.Image.Visible := True;

    DrawCardCustom(card);
  end;

  // Update scores
  if FDealerPile.Count > 1 then
    dealerCardVisible := FDealerPile.Cards[1].FaceUp
  else
    dealerCardVisible := False;

  UpdateScores(FGameOver or dealerCardVisible);
end;

procedure DrawCardCustom(ACard: TCard);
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

      Font.Size := 14;
      Font.Style := [fsBold];

      // Draw rank and suit in top-left
      TextOut(8, 5, RankSymbols[ACard.Rank]);
      Font.Size := 18;
      TextOut(8, 25, SuitSymbols[ACard.Suit]);

      // Draw large suit symbol in center
      Font.Size := 36;
      TextOut(CARD_WIDTH div 2 - 15, CARD_HEIGHT div 2 - 20, SuitSymbols[ACard.Suit]);

      // Draw rank and suit in bottom-right (rotated effect)
      Font.Size := 14;
      TextOut(CARD_WIDTH - 28, CARD_HEIGHT - 45, RankSymbols[ACard.Rank]);
      Font.Size := 18;
      TextOut(CARD_WIDTH - 28, CARD_HEIGHT - 25, SuitSymbols[ACard.Suit]);
    end
    else
    begin
      // Draw card back
      Brush.Color := clNavy;
      Rectangle(8, 8, CARD_WIDTH - 8, CARD_HEIGHT - 8);

      Pen.Color := clWhite;
      Pen.Width := 2;
      MoveTo(15, 15);
      LineTo(CARD_WIDTH - 15, CARD_HEIGHT - 15);
      MoveTo(CARD_WIDTH - 15, 15);
      LineTo(15, CARD_HEIGHT - 15);

      // Add some decorative elements
      Brush.Color := clWhite;
      Ellipse(CARD_WIDTH div 2 - 10, CARD_HEIGHT div 2 - 10,
              CARD_WIDTH div 2 + 10, CARD_HEIGHT div 2 + 10);
    end;
  end;
end;

end.
