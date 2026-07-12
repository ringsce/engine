unit BlackjackForm;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, StdCtrls, Interfaces,
  CardEngine, AssetsManager, solitaireform, loginmanager, apiconfig, gamerules
  //EkronGameDX10
  ;

type

  { TfrmBlackjack }

  TfrmBlackjack = class(TForm)
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormPaint(Sender: TObject);
  public
    constructor Create(TheOwner: TComponent); override;
  private
    FEngine: TCardGameEngine;
    FDeckPile: TCardPile;
    FPlayerPile: TCardPile;
    FDealerPile: TCardPile;
    FGameOver: Boolean;
    FGameAreaTop: Integer;
    FBackgroundImage: TBitmap;
    FCardBackImage: TBitmap;
    btnNewGame: TButton;
    btnHit: TButton;
    btnStand: TButton;
    lblPlayerScore: TLabel;
    lblDealerScore: TLabel;
    lblMessage: TLabel;
    procedure btnNewGameClick(Sender: TObject);
    procedure btnHitClick(Sender: TObject);
    procedure btnStandClick(Sender: TObject);
    procedure StartNewGame;
    procedure DealInitialCards;
    procedure PlayerHit;
    procedure PlayerStand;
    procedure DealerPlay;
    function CalculateScore(Pile: TCardPile): Integer;
    procedure UpdateScores(RevealDealer: Boolean = False);
    procedure CheckForBlackjack;
    procedure EndGame(const Message: string);
    procedure DrawCardOnCanvas(ACard: TCard; X, Y: Integer);
    procedure LoadAssets;
  end;

var
  frmBlackjack: TfrmBlackjack;

implementation

const
  CARD_WIDTH = 71;
  CARD_HEIGHT = 96;
  CARD_SPACING = 80;
  DEALER_Y = 140;
  PLAYER_Y = 300;
  CONTROL_HEIGHT = 120;

{ TfrmBlackjack }

constructor TfrmBlackjack.Create(TheOwner: TComponent);
begin
  // blackjackform.lfm exists, but this project's build scripts invoke fpc
  // directly instead of lazbuild, so the compiled ccg.res resource is never
  // regenerated from the .lfm and can go stale - CreateNew skips resource
  // loading entirely so this doesn't depend on that file being in sync.
  // It also means OnCreate/OnDestroy are never wired, so call FormCreate
  // directly here instead.
  CreateNew(TheOwner);
  FormCreate(Self);
end;

procedure TfrmBlackjack.FormCreate(Sender: TObject);
begin
  // Suppress hint
  if Sender = nil then ;

  // Setup form
  Caption := 'Ekron Old Lands';
  Width := 800;
  Height := 550;
  Position := poScreenCenter;
  Color := clGreen;
  DoubleBuffered := True;
  OnPaint := @FormPaint;
  OnDestroy := @FormDestroy;

  FGameAreaTop := CONTROL_HEIGHT;

  // Setup buttons
  btnNewGame := TButton.Create(Self);
  btnNewGame.Parent := Self;
  btnNewGame.Caption := 'New Game';
  btnNewGame.Width := 100;
  btnNewGame.Height := 35;
  btnNewGame.Left := 10;
  btnNewGame.Top := 10;
  btnNewGame.OnClick := @btnNewGameClick;

  btnHit := TButton.Create(Self);
  btnHit.Parent := Self;
  btnHit.Caption := 'Hit';
  btnHit.Width := 100;
  btnHit.Height := 35;
  btnHit.Left := 120;
  btnHit.Top := 10;
  btnHit.Enabled := False;
  btnHit.OnClick := @btnHitClick;

  btnStand := TButton.Create(Self);
  btnStand.Parent := Self;
  btnStand.Caption := 'Stand';
  btnStand.Width := 100;
  btnStand.Height := 35;
  btnStand.Left := 230;
  btnStand.Top := 10;
  btnStand.Enabled := False;
  btnStand.OnClick := @btnStandClick;

  // Setup labels
  lblDealerScore := TLabel.Create(Self);
  lblDealerScore.Parent := Self;
  lblDealerScore.Caption := 'Dealer: 0';
  lblDealerScore.Left := 10;
  lblDealerScore.Top := 55;
  lblDealerScore.Font.Size := 12;
  lblDealerScore.Font.Style := [fsBold];
  lblDealerScore.Transparent := False;
  lblDealerScore.Color := clGreen;

  lblPlayerScore := TLabel.Create(Self);
  lblPlayerScore.Parent := Self;
  lblPlayerScore.Caption := 'Player: 0';
  lblPlayerScore.Left := 10;
  lblPlayerScore.Top := 80;
  lblPlayerScore.Font.Size := 12;
  lblPlayerScore.Font.Style := [fsBold];
  lblPlayerScore.Transparent := False;
  lblPlayerScore.Color := clGreen;

  lblMessage := TLabel.Create(Self);
  lblMessage.Parent := Self;
  lblMessage.Caption := 'Click "New Game" to start';
  lblMessage.Left := 250;
  lblMessage.Top := 65;
  lblMessage.Font.Size := 14;
  lblMessage.Font.Style := [fsBold];
  lblMessage.Font.Color := clYellow;
  lblMessage.Transparent := False;
  lblMessage.Color := clGreen;
  lblMessage.AutoSize := True;

  // Initialize assets
  LoadAssets;

  // Initialize game engine
  FEngine := TCardGameEngine.Create(nil);

  FGameOver := True;
end;

procedure TfrmBlackjack.FormDestroy(Sender: TObject);
begin
  // Suppress hint
  if Sender = nil then ;
  
  if Assigned(FBackgroundImage) then
    FBackgroundImage.Free;
  if Assigned(FCardBackImage) then
    FCardBackImage.Free;
  FEngine.Free;
end;

procedure TfrmBlackjack.LoadAssets;
begin
  // Setup assets path
  {$IFDEF DARWIN}
  // On macOS .app bundle, assets are in Contents/Resources/assets
  if DirectoryExists(ExtractFilePath(ParamStr(0)) + '../Resources/assets') then
    Assets.SetAssetsPath(ExtractFilePath(ParamStr(0)) + '../Resources/assets')
  else
  {$ENDIF}
    Assets.SetAssetsPath('assets'); // Development/default path

  WriteLn('Assets path: ', Assets.AssetsPath);

  // Try to load background
  if Assets.FileExists('backgrounds/table.png') then
  begin
    FBackgroundImage := Assets.LoadImageCached('backgrounds/table.png');
    WriteLn('Loaded background image');
  end;

  // Try to load card back
  if Assets.FileExists('cards/card_back.png') then
  begin
    FCardBackImage := Assets.LoadImageCached('cards/card_back.png');
    WriteLn('Loaded card back image');
  end;
end;

procedure TfrmBlackjack.FormPaint(Sender: TObject);
var
  i: Integer;
  card: TCard;
begin
  // Suppress hint
  if Sender = nil then ;
  
  // Draw background if available
  if Assigned(FBackgroundImage) then
  begin
    Canvas.StretchDraw(Rect(0, 0, Width, Height), FBackgroundImage);
  end;

  if not Assigned(FEngine) then Exit;
  if not Assigned(FDealerPile) then Exit;

  // Draw dealer's cards
  for i := 0 to FDealerPile.Count - 1 do
  begin
    card := FDealerPile.Cards[i];
    DrawCardOnCanvas(card, 50 + (i * CARD_SPACING), DEALER_Y);
  end;

  // Draw player's cards
  if Assigned(FPlayerPile) then
  begin
    for i := 0 to FPlayerPile.Count - 1 do
    begin
      card := FPlayerPile.Cards[i];
      DrawCardOnCanvas(card, 50 + (i * CARD_SPACING), PLAYER_Y);
    end;
  end;
end;

procedure TfrmBlackjack.btnNewGameClick(Sender: TObject);
begin
  // Suppress hint
  if Sender = nil then ;
  
  StartNewGame;
end;

procedure TfrmBlackjack.btnHitClick(Sender: TObject);
begin
  // Suppress hint
  if Sender = nil then ;
  
  PlayerHit;
end;

procedure TfrmBlackjack.btnStandClick(Sender: TObject);
begin
  // Suppress hint
  if Sender = nil then ;
  
  PlayerStand;
end;

procedure TfrmBlackjack.StartNewGame;
begin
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

  // Redraw
  Invalidate;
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
  Invalidate;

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
  Invalidate;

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
    Invalidate;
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
    Invalidate;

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

procedure TfrmBlackjack.DrawCardOnCanvas(ACard: TCard; X, Y: Integer);
const
  SuitSymbols: array[TSuit] of string = ('♥', '♦', '♣', '♠');
  RankSymbols: array[TRank] of string = ('2', '3', '4', '5', '6', '7', '8', '9', '10', 'J', 'Q', 'K', 'A');
var
  isRed: Boolean;
begin
  if not Assigned(ACard) then Exit;

  // If we have a custom card back image and card is face down, use it
  if (not ACard.FaceUp) and Assigned(FCardBackImage) then
  begin
    Canvas.StretchDraw(Rect(X, Y, X + CARD_WIDTH, Y + CARD_HEIGHT), FCardBackImage);
    Exit;
  end;

  with Canvas do
  begin
    // Clear background
    Brush.Color := clWhite;
    Brush.Style := bsSolid;
    Pen.Color := clBlack;
    Pen.Width := 2;
    Rectangle(X, Y, X + CARD_WIDTH, Y + CARD_HEIGHT);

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
      TextOut(X + 8, Y + 5, RankSymbols[ACard.Rank]);
      Font.Size := 18;
      TextOut(X + 8, Y + 25, SuitSymbols[ACard.Suit]);

      // Draw large suit symbol in center
      Font.Size := 36;
      TextOut(X + CARD_WIDTH div 2 - 15, Y + CARD_HEIGHT div 2 - 20, SuitSymbols[ACard.Suit]);

      // Draw rank and suit in bottom-right
      Font.Size := 14;
      TextOut(X + CARD_WIDTH - 28, Y + CARD_HEIGHT - 45, RankSymbols[ACard.Rank]);
      Font.Size := 18;
      TextOut(X + CARD_WIDTH - 28, Y + CARD_HEIGHT - 25, SuitSymbols[ACard.Suit]);
    end
    else
    begin
      // Draw card back (fallback if no image)
      Brush.Color := clNavy;
      Rectangle(X + 8, Y + 8, X + CARD_WIDTH - 8, Y + CARD_HEIGHT - 8);

      Pen.Color := clWhite;
      Pen.Width := 2;
      MoveTo(X + 15, Y + 15);
      LineTo(X + CARD_WIDTH - 15, Y + CARD_HEIGHT - 15);
      MoveTo(X + CARD_WIDTH - 15, Y + 15);
      LineTo(X + 15, Y + CARD_HEIGHT - 15);

      // Add decorative circle
      Brush.Color := clWhite;
      Ellipse(X + CARD_WIDTH div 2 - 10, Y + CARD_HEIGHT div 2 - 10,
              X + CARD_WIDTH div 2 + 10, Y + CARD_HEIGHT div 2 + 10);
    end;
  end;
end;

end.
