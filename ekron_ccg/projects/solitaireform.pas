unit SolitaireForm;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, StdCtrls, ExtCtrls,
  CardEngine, Contnrs, Math;

type
  TMoveType = (mtDealStock, mtWasteToTableau, mtWasteToFoundation,
               mtTableauToTableau, mtTableauToFoundation, mtFoundationToTableau);

  TGameMove = class
    MoveType: TMoveType;
    SourcePile: TCardPile;
    DestPile: TCardPile;
    Card: TCard;
    WasFlipped: Boolean;
    FlippedCard: TCard;
    ScoreChange: Integer;
  end;

  { TfrmSolitaire }

  TfrmSolitaire = class(TForm)
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormPaint(Sender: TObject);
  public
    constructor Create(TheOwner: TComponent); override;
  private
    FEngine: TCardGameEngine;
    FStockPile: TCardPile;
    FWastePile: TCardPile;
    FFoundations: array[0..3] of TCardPile;
    FTableau: array[0..6] of TCardPile;
    FSelectedCard: TCard;
    FSelectedPile: TCardPile;
    FSelectedPileIndex: Integer;
    FSelectedCardIndex: Integer;

    FMoveHistory: TObjectList;
    FScore: Integer;
    FMoves: Integer;
    FStartTime: TDateTime;

    btnNewGame: TButton;
    btnUndo: TButton;
    btnAutoComplete: TButton;
    lblMessage: TLabel;
    lblScore: TLabel;
    lblMoves: TLabel;
    lblTime: TLabel;
    tmrGameTime: TTimer;

    procedure btnNewGameClick(Sender: TObject);
    procedure btnUndoClick(Sender: TObject);
    procedure btnAutoCompleteClick(Sender: TObject);
    procedure tmrGameTimeTimer(Sender: TObject);
    procedure StartNewGame;
    procedure DealCards;
    procedure CardClick(X, Y: Integer);
    procedure MouseDownHandler(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure DrawCardAt(ACard: TCard; X, Y: Integer);
    function CanMoveToFoundation(ACard: TCard; APile: TCardPile): Boolean;
    function CanMoveToTableau(ACard: TCard; APile: TCardPile): Boolean;
    function GetCardColor(ASuit: TSuit): Integer;

    procedure RecordMove(AMoveType: TMoveType; ASource, ADest: TCardPile; ACard: TCard; AScoreChange: Integer; AWasFlipped: Boolean = False; AFlippedCard: TCard = nil);
    procedure UndoLastMove;
    function CheckWin: Boolean;
    procedure HandleWin;
    function CanAutoComplete: Boolean;
    procedure AutoComplete;
    procedure AddScore(APoints: Integer);
    procedure UpdateScoreDisplay;
    procedure FlipTopCard(APile: TCardPile; var AWasFlipped: Boolean; var AFlippedCard: TCard);
  end;

var
  frmSolitaire: TfrmSolitaire;

implementation

const
  CARD_WIDTH = 71;
  CARD_HEIGHT = 96;
  CARD_SPACING = 20;
  TABLEAU_OVERLAP = 25;
  STOCK_X = 10;
  STOCK_Y = 70;
  WASTE_X = 100;
  WASTE_Y = 70;
  FOUNDATION_Y = 70;
  FOUNDATION_START_X = 300;
  TABLEAU_Y = 200;

  SCORE_WASTE_TO_TABLEAU = 5;
  SCORE_WASTE_TO_FOUNDATION = 10;
  SCORE_TABLEAU_TO_FOUNDATION = 10;
  SCORE_FLIP_CARD = 5;
  SCORE_FOUNDATION_TO_TABLEAU = -15;

{ TfrmSolitaire }

constructor TfrmSolitaire.Create(TheOwner: TComponent);
begin
  // This form has no .lfm resource, so the resource-loading inherited
  // Create would fail under RequireDerivedFormResource - CreateNew skips
  // that and also means OnCreate is never wired, so call FormCreate directly.
  CreateNew(TheOwner);
  FormCreate(Self);
end;

procedure TfrmSolitaire.FormCreate(Sender: TObject);
begin
  if Sender = nil then ;

  Caption := 'Klondike Solitaire';
  Width := 800;
  Height := 650;
  Position := poScreenCenter;
  Color := clGreen;
  DoubleBuffered := True;
  OnPaint := @FormPaint;
  OnMouseDown := @MouseDownHandler;
  OnDestroy := @FormDestroy;

  btnNewGame := TButton.Create(Self);
  btnNewGame.Parent := Self;
  btnNewGame.Caption := 'New Game';
  btnNewGame.Width := 100;
  btnNewGame.Height := 35;
  btnNewGame.Left := 10;
  btnNewGame.Top := 10;
  btnNewGame.OnClick := @btnNewGameClick;

  btnUndo := TButton.Create(Self);
  btnUndo.Parent := Self;
  btnUndo.Caption := 'Undo';
  btnUndo.Width := 80;
  btnUndo.Height := 35;
  btnUndo.Left := 120;
  btnUndo.Top := 10;
  btnUndo.OnClick := @btnUndoClick;
  btnUndo.Enabled := False;

  btnAutoComplete := TButton.Create(Self);
  btnAutoComplete.Parent := Self;
  btnAutoComplete.Caption := 'Auto-Complete';
  btnAutoComplete.Width := 120;
  btnAutoComplete.Height := 35;
  btnAutoComplete.Left := 210;
  btnAutoComplete.Top := 10;
  btnAutoComplete.OnClick := @btnAutoCompleteClick;
  btnAutoComplete.Enabled := False;

  lblMessage := TLabel.Create(Self);
  lblMessage.Parent := Self;
  lblMessage.Caption := 'Click "New Game" to start';
  lblMessage.Left := 350;
  lblMessage.Top := 20;
  lblMessage.Font.Size := 10;
  lblMessage.Font.Style := [fsBold];
  lblMessage.Font.Color := clYellow;
  lblMessage.Transparent := False;
  lblMessage.Color := clGreen;
  lblMessage.AutoSize := True;

  lblScore := TLabel.Create(Self);
  lblScore.Parent := Self;
  lblScore.Caption := 'Score: 0';
  lblScore.Left := 650;
  lblScore.Top := 10;
  lblScore.Font.Size := 10;
  lblScore.Font.Style := [fsBold];
  lblScore.Font.Color := clWhite;
  lblScore.Transparent := False;
  lblScore.Color := clGreen;
  lblScore.AutoSize := True;

  lblMoves := TLabel.Create(Self);
  lblMoves.Parent := Self;
  lblMoves.Caption := 'Moves: 0';
  lblMoves.Left := 650;
  lblMoves.Top := 28;
  lblMoves.Font.Size := 9;
  lblMoves.Font.Color := clWhite;
  lblMoves.Transparent := False;
  lblMoves.Color := clGreen;
  lblMoves.AutoSize := True;

  lblTime := TLabel.Create(Self);
  lblTime.Parent := Self;
  lblTime.Caption := 'Time: 0:00';
  lblTime.Left := 650;
  lblTime.Top := 44;
  lblTime.Font.Size := 9;
  lblTime.Font.Color := clWhite;
  lblTime.Transparent := False;
  lblTime.Color := clGreen;
  lblTime.AutoSize := True;

  tmrGameTime := TTimer.Create(Self);
  tmrGameTime.Interval := 1000;
  tmrGameTime.OnTimer := @tmrGameTimeTimer;
  tmrGameTime.Enabled := False;

  FEngine := TCardGameEngine.Create(nil);
  FMoveHistory := TObjectList.Create(True);

  FSelectedCard := nil;
  FSelectedPile := nil;
  FSelectedPileIndex := -1;
  FSelectedCardIndex := -1;
  FScore := 0;
  FMoves := 0;
end;

procedure TfrmSolitaire.FormDestroy(Sender: TObject);
begin
  if Sender = nil then ;
  FMoveHistory.Free;
  FEngine.Free;
end;

procedure TfrmSolitaire.FormPaint(Sender: TObject);
var
  i, j: Integer;
  card: TCard;
  x, y: Integer;
begin
  if Sender = nil then ;
  if not Assigned(FEngine) then Exit;
  if not Assigned(FStockPile) then Exit;

  with Canvas do
  begin
    Brush.Color := clWhite;
    Pen.Color := clBlack;
    Pen.Width := 2;
    Rectangle(STOCK_X, STOCK_Y, STOCK_X + CARD_WIDTH, STOCK_Y + CARD_HEIGHT);
  end;

  if FStockPile.Count > 0 then
  begin
    card := FStockPile.TopCard;
    card.FaceUp := False;
    DrawCardAt(card, STOCK_X, STOCK_Y);
  end;

  with Canvas do
  begin
    Brush.Color := clWhite;
    Pen.Color := clBlack;
    Pen.Width := 2;
    Rectangle(WASTE_X, WASTE_Y, WASTE_X + CARD_WIDTH, WASTE_Y + CARD_HEIGHT);
  end;

  if FWastePile.Count > 0 then
  begin
    card := FWastePile.TopCard;
    card.FaceUp := True;
    DrawCardAt(card, WASTE_X, WASTE_Y);
  end;

  for i := 0 to 3 do
  begin
    x := FOUNDATION_START_X + (i * (CARD_WIDTH + CARD_SPACING));

    with Canvas do
    begin
      Brush.Color := clWhite;
      Pen.Color := clBlack;
      Pen.Width := 2;
      Rectangle(x, FOUNDATION_Y, x + CARD_WIDTH, FOUNDATION_Y + CARD_HEIGHT);
    end;

    if FFoundations[i].Count > 0 then
    begin
      card := FFoundations[i].TopCard;
      card.FaceUp := True;
      DrawCardAt(card, x, FOUNDATION_Y);
    end;
  end;

  for i := 0 to 6 do
  begin
    x := 10 + (i * (CARD_WIDTH + CARD_SPACING));
    y := TABLEAU_Y;

    if FTableau[i].Count = 0 then
    begin
      with Canvas do
      begin
        Brush.Color := clWhite;
        Pen.Color := clBlack;
        Pen.Width := 2;
        Rectangle(x, y, x + CARD_WIDTH, y + CARD_HEIGHT);
      end;
    end
    else
    begin
      for j := 0 to FTableau[i].Count - 1 do
      begin
        card := FTableau[i].Cards[j];
        DrawCardAt(card, x, y);
        y := y + TABLEAU_OVERLAP;
      end;
    end;
  end;
end;

procedure TfrmSolitaire.btnNewGameClick(Sender: TObject);
begin
  if Sender = nil then ;
  StartNewGame;
end;

procedure TfrmSolitaire.btnUndoClick(Sender: TObject);
begin
  if Sender = nil then ;
  UndoLastMove;
end;

procedure TfrmSolitaire.btnAutoCompleteClick(Sender: TObject);
begin
  if Sender = nil then ;
  AutoComplete;
end;

procedure TfrmSolitaire.tmrGameTimeTimer(Sender: TObject);
var
  elapsed: Integer;
  minutes, seconds: Integer;
begin
  if Sender = nil then ;
  elapsed := Trunc((Now - FStartTime) * 86400);
  minutes := elapsed div 60;
  seconds := elapsed mod 60;
  lblTime.Caption := Format('Time: %d:%0.2d', [minutes, seconds]);
end;

procedure TfrmSolitaire.StartNewGame;
var
  i: Integer;
begin
  FEngine.NewGame;
  FMoveHistory.Clear;

  FStockPile := FEngine.CreatePile('Stock');
  FWastePile := FEngine.CreatePile('Waste');

  for i := 0 to 3 do
    FFoundations[i] := FEngine.CreatePile('Foundation' + IntToStr(i));

  for i := 0 to 6 do
    FTableau[i] := FEngine.CreatePile('Tableau' + IntToStr(i));

  while FEngine.Deck.CardsRemaining > 0 do
    FStockPile.AddCard(FEngine.Deck.Draw);

  DealCards;

  FSelectedCard := nil;
  FSelectedPile := nil;
  FScore := 0;
  FMoves := 0;
  FStartTime := Now;

  UpdateScoreDisplay;
  lblMessage.Caption := 'Click cards to select and move them';
  btnUndo.Enabled := False;
  btnAutoComplete.Enabled := False;
  tmrGameTime.Enabled := True;

  Invalidate;
end;

procedure TfrmSolitaire.DealCards;
var
  col, row: Integer;
  card: TCard;
begin
  for col := 0 to 6 do
  begin
    for row := 0 to col do
    begin
      if FStockPile.Count > 0 then
      begin
        card := FStockPile.RemoveCard;
        card.FaceUp := (row = col);
        FTableau[col].AddCard(card);
      end;
    end;
  end;
end;

procedure TfrmSolitaire.MouseDownHandler(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  if Sender = nil then ;
  if Shift = [] then ;
  if Button = mbLeft then
    CardClick(X, Y);
end;

procedure TfrmSolitaire.CardClick(X, Y: Integer);
var
  i, j: Integer;
  cardX, cardY: Integer;
  clickedCard: TCard;
  clickedPile: TCardPile;
  clickedPileIndex, clickedCardIndex: Integer;
  dealtCard: TCard;
  wasFlipped: Boolean;
  flippedCard: TCard;
  scoreChange: Integer;
begin
  clickedCard := nil;
  clickedPile := nil;
  clickedPileIndex := -1;
  clickedCardIndex := -1;

  if (X >= STOCK_X) and (X <= STOCK_X + CARD_WIDTH) and
     (Y >= STOCK_Y) and (Y <= STOCK_Y + CARD_HEIGHT) then
  begin
    if FStockPile.Count > 0 then
    begin
      dealtCard := FStockPile.TopCard;
      FEngine.DealCard(FStockPile, FWastePile, True);
      RecordMove(mtDealStock, FStockPile, FWastePile, dealtCard, 0);
      Inc(FMoves);
      UpdateScoreDisplay;
      lblMessage.Caption := 'Card dealt to waste pile';
      btnUndo.Enabled := True;
      Invalidate;
      Exit;
    end;
  end;

  if (X >= WASTE_X) and (X <= WASTE_X + CARD_WIDTH) and
     (Y >= WASTE_Y) and (Y <= WASTE_Y + CARD_HEIGHT) then
  begin
    if FWastePile.Count > 0 then
    begin
      clickedCard := FWastePile.TopCard;
      clickedPile := FWastePile;
      clickedCardIndex := FWastePile.Count - 1;
    end;
  end;

  if clickedCard = nil then
  begin
    for i := 0 to 3 do
    begin
      cardX := FOUNDATION_START_X + (i * (CARD_WIDTH + CARD_SPACING));
      if (X >= cardX) and (X <= cardX + CARD_WIDTH) and
         (Y >= FOUNDATION_Y) and (Y <= FOUNDATION_Y + CARD_HEIGHT) then
      begin
        if FFoundations[i].Count > 0 then
        begin
          clickedCard := FFoundations[i].TopCard;
          clickedPile := FFoundations[i];
          clickedPileIndex := i + 100;
          clickedCardIndex := FFoundations[i].Count - 1;
        end
        else if Assigned(FSelectedCard) then
        begin
          if CanMoveToFoundation(FSelectedCard, FFoundations[i]) then
          begin
            FSelectedPile.Cards.Extract(FSelectedCard);
            FFoundations[i].AddCard(FSelectedCard);

            wasFlipped := False;
            flippedCard := nil;
            FlipTopCard(FSelectedPile, wasFlipped, flippedCard);

            if FSelectedPile = FWastePile then
              scoreChange := SCORE_WASTE_TO_FOUNDATION
            else
              scoreChange := SCORE_TABLEAU_TO_FOUNDATION;

            if wasFlipped then
              scoreChange := scoreChange + SCORE_FLIP_CARD;

            if FSelectedPile = FWastePile then
              RecordMove(mtWasteToFoundation, FSelectedPile, FFoundations[i], FSelectedCard, scoreChange, wasFlipped, flippedCard)
            else
              RecordMove(mtTableauToFoundation, FSelectedPile, FFoundations[i], FSelectedCard, scoreChange, wasFlipped, flippedCard);

            AddScore(scoreChange);
            Inc(FMoves);
            UpdateScoreDisplay;
            lblMessage.Caption := 'Moved to foundation!';
            FSelectedCard := nil;
            FSelectedPile := nil;
            btnUndo.Enabled := True;

            if CheckWin then
              HandleWin
            else if CanAutoComplete then
              btnAutoComplete.Enabled := True;

            Invalidate;
            Exit;
          end;
        end;
        Break;
      end;
    end;
  end;

  if clickedCard = nil then
  begin
    for i := 0 to 6 do
    begin
      cardX := 10 + (i * (CARD_WIDTH + CARD_SPACING));
      cardY := TABLEAU_Y;

      for j := 0 to FTableau[i].Count - 1 do
      begin
        if (X >= cardX) and (X <= cardX + CARD_WIDTH) and
           (Y >= cardY) and (Y <= cardY + CARD_HEIGHT) then
        begin
          clickedCard := FTableau[i].Cards[j];
          clickedPile := FTableau[i];
          clickedPileIndex := i;
          clickedCardIndex := j;
          Break;
        end;
        cardY := cardY + TABLEAU_OVERLAP;
      end;

      if (clickedCard = nil) and (FTableau[i].Count = 0) and
         (X >= cardX) and (X <= cardX + CARD_WIDTH) and
         (Y >= TABLEAU_Y) and (Y <= TABLEAU_Y + CARD_HEIGHT) then
      begin
        if Assigned(FSelectedCard) and CanMoveToTableau(FSelectedCard, FTableau[i]) then
        begin
          FSelectedPile.Cards.Extract(FSelectedCard);
          FTableau[i].AddCard(FSelectedCard);

          wasFlipped := False;
          flippedCard := nil;
          FlipTopCard(FSelectedPile, wasFlipped, flippedCard);

          scoreChange := 0;
          if FSelectedPile = FWastePile then
            scoreChange := SCORE_WASTE_TO_TABLEAU
          else if FSelectedPileIndex >= 100 then
            scoreChange := SCORE_FOUNDATION_TO_TABLEAU;

          if wasFlipped then
            scoreChange := scoreChange + SCORE_FLIP_CARD;

          if FSelectedPile = FWastePile then
            RecordMove(mtWasteToTableau, FSelectedPile, FTableau[i], FSelectedCard, scoreChange, wasFlipped, flippedCard)
          else if FSelectedPileIndex >= 100 then
            RecordMove(mtFoundationToTableau, FSelectedPile, FTableau[i], FSelectedCard, scoreChange, wasFlipped, flippedCard)
          else
            RecordMove(mtTableauToTableau, FSelectedPile, FTableau[i], FSelectedCard, scoreChange, wasFlipped, flippedCard);

          AddScore(scoreChange);
          Inc(FMoves);
          UpdateScoreDisplay;
          lblMessage.Caption := 'Moved to tableau!';
          FSelectedCard := nil;
          FSelectedPile := nil;
          btnUndo.Enabled := True;
          Invalidate;
          Exit;
        end;
      end;
    end;
  end;

  if Assigned(clickedCard) then
  begin
    if FSelectedCard = nil then
    begin
      if clickedCard.FaceUp then
      begin
        FSelectedCard := clickedCard;
        FSelectedPile := clickedPile;
        FSelectedPileIndex := clickedPileIndex;
        FSelectedCardIndex := clickedCardIndex;
        lblMessage.Caption := 'Selected: ' + clickedCard.ToString;
        Invalidate;
      end;
    end
    else
    begin
      if clickedPile <> FSelectedPile then
      begin
        if clickedPileIndex >= 100 then
        begin
          if CanMoveToFoundation(FSelectedCard, clickedPile) then
          begin
            FSelectedPile.Cards.Extract(FSelectedCard);
            clickedPile.AddCard(FSelectedCard);

            wasFlipped := False;
            flippedCard := nil;
            FlipTopCard(FSelectedPile, wasFlipped, flippedCard);

            if FSelectedPile = FWastePile then
              scoreChange := SCORE_WASTE_TO_FOUNDATION
            else
              scoreChange := SCORE_TABLEAU_TO_FOUNDATION;

            if wasFlipped then
              scoreChange := scoreChange + SCORE_FLIP_CARD;

            if FSelectedPile = FWastePile then
              RecordMove(mtWasteToFoundation, FSelectedPile, clickedPile, FSelectedCard, scoreChange, wasFlipped, flippedCard)
            else
              RecordMove(mtTableauToFoundation, FSelectedPile, clickedPile, FSelectedCard, scoreChange, wasFlipped, flippedCard);

            AddScore(scoreChange);
            Inc(FMoves);
            UpdateScoreDisplay;
            lblMessage.Caption := 'Moved to foundation!';
            btnUndo.Enabled := True;

            if CheckWin then
              HandleWin
            else if CanAutoComplete then
              btnAutoComplete.Enabled := True;
          end
          else
            lblMessage.Caption := 'Cannot move there';
        end
        else if CanMoveToTableau(FSelectedCard, clickedPile) then
        begin
          FSelectedPile.Cards.Extract(FSelectedCard);
          clickedPile.AddCard(FSelectedCard);

          wasFlipped := False;
          flippedCard := nil;
          FlipTopCard(FSelectedPile, wasFlipped, flippedCard);

          scoreChange := 0;
          if FSelectedPile = FWastePile then
            scoreChange := SCORE_WASTE_TO_TABLEAU
          else if FSelectedPileIndex >= 100 then
            scoreChange := SCORE_FOUNDATION_TO_TABLEAU;

          if wasFlipped then
            scoreChange := scoreChange + SCORE_FLIP_CARD;

          if FSelectedPile = FWastePile then
            RecordMove(mtWasteToTableau, FSelectedPile, clickedPile, FSelectedCard, scoreChange, wasFlipped, flippedCard)
          else if FSelectedPileIndex >= 100 then
            RecordMove(mtFoundationToTableau, FSelectedPile, clickedPile, FSelectedCard, scoreChange, wasFlipped, flippedCard)
          else
            RecordMove(mtTableauToTableau, FSelectedPile, clickedPile, FSelectedCard, scoreChange, wasFlipped, flippedCard);

          AddScore(scoreChange);
          Inc(FMoves);
          UpdateScoreDisplay;
          lblMessage.Caption := 'Moved!';
          btnUndo.Enabled := True;
        end
        else
          lblMessage.Caption := 'Invalid move';
      end;

      FSelectedCard := nil;
      FSelectedPile := nil;
      Invalidate;
    end;
  end;
end;

procedure TfrmSolitaire.RecordMove(AMoveType: TMoveType; ASource, ADest: TCardPile; ACard: TCard; AScoreChange: Integer; AWasFlipped: Boolean; AFlippedCard: TCard);
var
  move: TGameMove;
begin
  move := TGameMove.Create;
  move.MoveType := AMoveType;
  move.SourcePile := ASource;
  move.DestPile := ADest;
  move.Card := ACard;
  move.WasFlipped := AWasFlipped;
  move.FlippedCard := AFlippedCard;
  move.ScoreChange := AScoreChange;
  FMoveHistory.Add(move);
end;

procedure TfrmSolitaire.UndoLastMove;
var
  move: TGameMove;
begin
  if FMoveHistory.Count = 0 then Exit;

  move := TGameMove(FMoveHistory[FMoveHistory.Count - 1]);

  move.DestPile.Cards.Extract(move.Card);
  move.SourcePile.AddCard(move.Card);

  if move.MoveType = mtDealStock then
    move.Card.FaceUp := False;

  if move.WasFlipped and Assigned(move.FlippedCard) then
    move.FlippedCard.FaceUp := False;

  AddScore(-move.ScoreChange);

  FMoveHistory.Delete(FMoveHistory.Count - 1);

  Dec(FMoves);
  UpdateScoreDisplay;
  lblMessage.Caption := 'Move undone';
  btnUndo.Enabled := FMoveHistory.Count > 0;
  btnAutoComplete.Enabled := False;

  Invalidate;
end;

function TfrmSolitaire.CheckWin: Boolean;
var
  i: Integer;
begin
  Result := True;
  for i := 0 to 3 do
  begin
    if FFoundations[i].Count <> 13 then
    begin
      Result := False;
      Break;
    end;
  end;
end;

procedure TfrmSolitaire.HandleWin;
var
  elapsed: Integer;
  minutes, seconds: Integer;
  bonusPoints: Integer;
begin
  tmrGameTime.Enabled := False;
  elapsed := Trunc((Now - FStartTime) * 86400);
  minutes := elapsed div 60;
  seconds := elapsed mod 60;

  bonusPoints := Max(0, 10000 - (elapsed * 10));
  AddScore(bonusPoints);
  UpdateScoreDisplay;

  lblMessage.Caption := Format('YOU WIN! Time: %d:%0.2d  Score: %d', [minutes, seconds, FScore]);
  lblMessage.Font.Size := 12;
  btnAutoComplete.Enabled := False;
end;

function TfrmSolitaire.CanAutoComplete: Boolean;
var
  i, j: Integer;
begin
  Result := True;

  for i := 0 to 6 do
  begin
    for j := 0 to FTableau[i].Count - 1 do
    begin
      if not FTableau[i].Cards[j].FaceUp then
      begin
        Result := False;
        Exit;
      end;
    end;
  end;

  if FStockPile.Count > 0 then
    Result := False;
end;

procedure TfrmSolitaire.AutoComplete;
var
  i, j: Integer;
  moved: Boolean;
  card: TCard;
  scoreChange: Integer;
begin
  if not CanAutoComplete then Exit;

  lblMessage.Caption := 'Auto-completing...';
  btnAutoComplete.Enabled := False;

  repeat
    moved := False;

    if FWastePile.Count > 0 then
    begin
      card := FWastePile.TopCard;
      for j := 0 to 3 do
      begin
        if CanMoveToFoundation(card, FFoundations[j]) then
        begin
          FWastePile.Cards.Extract(card);
          FFoundations[j].AddCard(card);
          scoreChange := SCORE_WASTE_TO_FOUNDATION;
          RecordMove(mtWasteToFoundation, FWastePile, FFoundations[j], card, scoreChange);
          AddScore(scoreChange);
          moved := True;
          Break;
        end;
      end;
    end;

    if not moved then
    begin
      for i := 0 to 6 do
      begin
        if FTableau[i].Count > 0 then
        begin
          card := FTableau[i].TopCard;
          for j := 0 to 3 do
          begin
            if CanMoveToFoundation(card, FFoundations[j]) then
            begin
              FTableau[i].Cards.Extract(card);
              FFoundations[j].AddCard(card);
              scoreChange := SCORE_TABLEAU_TO_FOUNDATION;
              RecordMove(mtTableauToFoundation, FTableau[i], FFoundations[j], card, scoreChange);
              AddScore(scoreChange);
              moved := True;
              Break;
            end;
          end;
          if moved then Break;
        end;
      end;
    end;

    Inc(FMoves);
    UpdateScoreDisplay;
    Invalidate;
    Application.ProcessMessages;

    if CheckWin then
    begin
      HandleWin;
      Exit;
    end;
  until not moved;
end;

procedure TfrmSolitaire.AddScore(APoints: Integer);
begin
  FScore := FScore + APoints;
  if FScore < 0 then FScore := 0;
end;

procedure TfrmSolitaire.UpdateScoreDisplay;
begin
  lblScore.Caption := 'Score: ' + IntToStr(FScore);
  lblMoves.Caption := 'Moves: ' + IntToStr(FMoves);
end;

procedure TfrmSolitaire.FlipTopCard(APile: TCardPile; var AWasFlipped: Boolean; var AFlippedCard: TCard);
var
  i: Integer;
  topCard: TCard;
begin
  AWasFlipped := False;
  AFlippedCard := nil;

  for i := 0 to 6 do
  begin
    if FTableau[i] = APile then
    begin
      if APile.Count > 0 then
      begin
        topCard := APile.TopCard;
        if not topCard.FaceUp then
        begin
          topCard.FaceUp := True;
          AWasFlipped := True;
          AFlippedCard := topCard;
        end;
      end;
      Break;
    end;
  end;
end;

function TfrmSolitaire.CanMoveToFoundation(ACard: TCard; APile: TCardPile): Boolean;
var
  topCard: TCard;
begin
  Result := False;

  if APile.Count = 0 then
  begin
    Result := (ACard.Rank = rAce);
  end
  else
  begin
    topCard := APile.TopCard;
    Result := (ACard.Suit = topCard.Suit) and
              (Ord(ACard.Rank) = Ord(topCard.Rank) + 1);
  end;
end;

function TfrmSolitaire.CanMoveToTableau(ACard: TCard; APile: TCardPile): Boolean;
var
  topCard: TCard;
begin
  Result := False;

  if APile.Count = 0 then
  begin
    Result := (ACard.Rank = rKing);
  end
  else
  begin
    topCard := APile.TopCard;
    Result := (GetCardColor(ACard.Suit) <> GetCardColor(topCard.Suit)) and
              (Ord(ACard.Rank) = Ord(topCard.Rank) - 1);
  end;
end;

function TfrmSolitaire.GetCardColor(ASuit: TSuit): Integer;
begin
  if (ASuit = sHearts) or (ASuit = sDiamonds) then
    Result := 0
  else
    Result := 1;
end;

procedure TfrmSolitaire.DrawCardAt(ACard: TCard; X, Y: Integer);
const
  SuitSymbols: array[TSuit] of string = ('♥', '♦', '♣', '♠');
  RankSymbols: array[TRank] of string = ('2', '3', '4', '5', '6', '7', '8', '9', '10', 'J', 'Q', 'K', 'A');
var
  isRed: Boolean;
begin
  if not Assigned(ACard) then Exit;

  with Canvas do
  begin
    Brush.Color := clWhite;
    Brush.Style := bsSolid;
    Pen.Color := clBlack;
    Pen.Width := 2;
    Rectangle(X, Y, X + CARD_WIDTH, Y + CARD_HEIGHT);

    if ACard.FaceUp then
    begin
      isRed := (ACard.Suit = sHearts) or (ACard.Suit = sDiamonds);
      if isRed then
        Font.Color := clRed
      else
        Font.Color := clBlack;

      Font.Size := 14;
      Font.Style := [fsBold];

      TextOut(X + 8, Y + 5, RankSymbols[ACard.Rank]);
      Font.Size := 18;
      TextOut(X + 8, Y + 25, SuitSymbols[ACard.Suit]);

      Font.Size := 36;
      TextOut(X + CARD_WIDTH div 2 - 15, Y + CARD_HEIGHT div 2 - 20, SuitSymbols[ACard.Suit]);

      Font.Size := 14;
      TextOut(X + CARD_WIDTH - 28, Y + CARD_HEIGHT - 45, RankSymbols[ACard.Rank]);
      Font.Size := 18;
      TextOut(X + CARD_WIDTH - 28, Y + CARD_HEIGHT - 25, SuitSymbols[ACard.Suit]);
    end
    else
    begin
      Brush.Color := clNavy;
      Rectangle(X + 8, Y + 8, X + CARD_WIDTH - 8, Y + CARD_HEIGHT - 8);

      Pen.Color := clWhite;
      Pen.Width := 2;
      MoveTo(X + 15, Y + 15);
      LineTo(X + CARD_WIDTH - 15, Y + CARD_HEIGHT - 15);
      MoveTo(X + CARD_WIDTH - 15, Y + 15);
      LineTo(X + 15, Y + CARD_HEIGHT - 15);

      Brush.Color := clWhite;
      Ellipse(X + CARD_WIDTH div 2 - 10, Y + CARD_HEIGHT div 2 - 10,
              X + CARD_WIDTH div 2 + 10, Y + CARD_HEIGHT div 2 + 10);
    end;
  end;
end;

end.
