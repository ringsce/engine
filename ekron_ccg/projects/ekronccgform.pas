unit EkronCCGForm;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, StdCtrls,
  EkronGame;

type

  { TfrmEkronCCG }

  TfrmEkronCCG = class(TForm)
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormPaint(Sender: TObject);
  public
    constructor Create(TheOwner: TComponent); override;
  private
    FEngine: TEkronGameEngine;

    btnNewGame: TButton;
    btnNextPhase: TButton;
    btnEndTurn: TButton;
    lblStatus: TLabel;
    lblOpponent: TLabel;
    lblPlayer: TLabel;

    procedure StartNewGame;
    procedure SetMessage(const AMsg: string);
    procedure UpdateStatusLabels;
    procedure CheckGameOver;
    procedure DrawEkronCardOnCanvas(ACard: TEkronCard; X, Y: Integer);
    procedure DrawCardBackOnCanvas(X, Y: Integer);
    procedure MouseDownHandler(Sender: TObject; Button: TMouseButton;
                              Shift: TShiftState; X, Y: Integer);
    procedure btnNewGameClick(Sender: TObject);
    procedure btnNextPhaseClick(Sender: TObject);
    procedure btnEndTurnClick(Sender: TObject);
  public
  end;

implementation

const
  CARD_WIDTH    = 90;
  CARD_HEIGHT   = 120;
  CARD_SPACING  = 100;
  ROW_LEFT      = 10;
  OPPONENT_HAND_Y = 40;
  OPPONENT_PLAY_Y = 180;
  PLAYER_PLAY_Y   = 330;
  HAND_Y          = 480;

  TypeColors: array[TCardType] of TColor =
    (clRed, clSilver, clPurple, clGreen, clMaroon);
  TypeNames: array[TCardType] of string =
    ('HERO', 'WEAPON', 'EFFECT', 'ALLY', 'VILLAIN');

{ TfrmEkronCCG }

constructor TfrmEkronCCG.Create(TheOwner: TComponent);
begin
  // This form has no .lfm resource, so the resource-loading inherited
  // Create would fail under RequireDerivedFormResource - CreateNew skips
  // that and also means OnCreate is never wired, so call FormCreate directly.
  CreateNew(TheOwner);
  FormCreate(Self);
end;

procedure TfrmEkronCCG.FormCreate(Sender: TObject);
begin
  if Sender = nil then ;

  Caption := 'Ekron CCG';
  Width := 900;
  Height := 620;
  Position := poScreenCenter;
  Color := clNavy;
  DoubleBuffered := True;
  OnPaint := @FormPaint;
  OnMouseDown := @MouseDownHandler;
  OnDestroy := @FormDestroy;

  btnNewGame := TButton.Create(Self);
  btnNewGame.Parent := Self;
  btnNewGame.Caption := 'New Game';
  btnNewGame.SetBounds(10, 10, 100, 32);
  btnNewGame.OnClick := @btnNewGameClick;

  btnNextPhase := TButton.Create(Self);
  btnNextPhase.Parent := Self;
  btnNextPhase.Caption := 'Next Phase';
  btnNextPhase.SetBounds(120, 10, 100, 32);
  btnNextPhase.OnClick := @btnNextPhaseClick;

  btnEndTurn := TButton.Create(Self);
  btnEndTurn.Parent := Self;
  btnEndTurn.Caption := 'End Turn';
  btnEndTurn.SetBounds(230, 10, 100, 32);
  btnEndTurn.OnClick := @btnEndTurnClick;

  lblStatus := TLabel.Create(Self);
  lblStatus.Parent := Self;
  lblStatus.SetBounds(340, 18, 540, 20);
  lblStatus.Font.Color := clYellow;
  lblStatus.Font.Style := [fsBold];
  lblStatus.Caption := 'Click "New Game" to start';

  lblOpponent := TLabel.Create(Self);
  lblOpponent.Parent := Self;
  lblOpponent.SetBounds(ROW_LEFT, 145, 500, 20);
  lblOpponent.Font.Color := clWhite;

  lblPlayer := TLabel.Create(Self);
  lblPlayer.Parent := Self;
  lblPlayer.SetBounds(ROW_LEFT, 455, 700, 20);
  lblPlayer.Font.Color := clWhite;

  FEngine := nil;
end;

procedure TfrmEkronCCG.FormDestroy(Sender: TObject);
begin
  if Sender = nil then ;
  FEngine.Free;
end;

procedure TfrmEkronCCG.StartNewGame;
begin
  FreeAndNil(FEngine);
  FEngine := TEkronGameEngine.Create(ptHuman, ptAI);
  FEngine.StartGame;
  SetMessage('Your turn - Draw phase. Click Next Phase to continue.');
  Invalidate;
end;

procedure TfrmEkronCCG.SetMessage(const AMsg: string);
begin
  lblStatus.Caption := AMsg;
end;

procedure TfrmEkronCCG.UpdateStatusLabels;
const
  PhaseNames: array[TGamePhase] of string = ('Draw', 'Main', 'Combat', 'End');
begin
  if not Assigned(FEngine) then Exit;
  lblOpponent.Caption := Format('Opponent - HP: %d  Mana: %d/%d',
    [FEngine.FPlayer2.Health, FEngine.FPlayer2.Mana, FEngine.FPlayer2.MaxMana]);
  lblPlayer.Caption := Format('You - HP: %d  Mana: %d/%d   Turn %d, %s phase',
    [FEngine.FPlayer1.Health, FEngine.FPlayer1.Mana, FEngine.FPlayer1.MaxMana,
     FEngine.TurnNumber, PhaseNames[FEngine.CurrentPhase]]);
end;

procedure TfrmEkronCCG.CheckGameOver;
begin
  if not Assigned(FEngine) then Exit;
  if FEngine.FPlayer1.IsDefeated then
    SetMessage('You have been defeated! Click New Game to try again.')
  else if FEngine.FPlayer2.IsDefeated then
    SetMessage('Victory! Click New Game to play again.');
end;

procedure TfrmEkronCCG.DrawEkronCardOnCanvas(ACard: TEkronCard; X, Y: Integer);
begin
  if not Assigned(ACard) then Exit;
  with Canvas do
  begin
    if ACard.IsTapped then
      Brush.Color := clGray
    else
      Brush.Color := TypeColors[ACard.CardType];
    Brush.Style := bsSolid;
    Pen.Color := clBlack;
    Pen.Width := 2;
    Rectangle(X, Y, X + CARD_WIDTH, Y + CARD_HEIGHT);

    Font.Style := [fsBold];

    Font.Color := clWhite;
    Font.Size := 8;
    TextOut(X + 4, Y + 4, TypeNames[ACard.CardType]);

    Font.Size := 9;
    TextOut(X + 4, Y + 22, ACard.Name);

    Font.Size := 10;
    TextOut(X + 4, Y + CARD_HEIGHT - 20,
      Format('%d/%d', [ACard.CurrentAttack, ACard.CurrentDefense]));

    Font.Color := clYellow;
    Font.Size := 12;
    TextOut(X + CARD_WIDTH - 20, Y + 4, IntToStr(ACard.Cost));
  end;
end;

procedure TfrmEkronCCG.DrawCardBackOnCanvas(X, Y: Integer);
begin
  with Canvas do
  begin
    Brush.Color := clBlue;
    Brush.Style := bsSolid;
    Pen.Color := clBlack;
    Pen.Width := 2;
    Rectangle(X, Y, X + CARD_WIDTH, Y + CARD_HEIGHT);
  end;
end;

procedure TfrmEkronCCG.FormPaint(Sender: TObject);
var
  i: Integer;
begin
  if Sender = nil then ;

  Canvas.Brush.Color := clNavy;
  Canvas.FillRect(ClientRect);

  if not Assigned(FEngine) then Exit;

  UpdateStatusLabels;

  for i := 0 to FEngine.FPlayer2.Hand.Count - 1 do
    DrawCardBackOnCanvas(ROW_LEFT + i * CARD_SPACING, OPPONENT_HAND_Y);

  for i := 0 to FEngine.FPlayer2.PlayArea.Count - 1 do
    DrawEkronCardOnCanvas(FEngine.FPlayer2.PlayArea.Cards[i],
      ROW_LEFT + i * CARD_SPACING, OPPONENT_PLAY_Y);

  for i := 0 to FEngine.FPlayer1.PlayArea.Count - 1 do
    DrawEkronCardOnCanvas(FEngine.FPlayer1.PlayArea.Cards[i],
      ROW_LEFT + i * CARD_SPACING, PLAYER_PLAY_Y);

  for i := 0 to FEngine.FPlayer1.Hand.Count - 1 do
    DrawEkronCardOnCanvas(FEngine.FPlayer1.Hand.Cards[i],
      ROW_LEFT + i * CARD_SPACING, HAND_Y);
end;

procedure TfrmEkronCCG.MouseDownHandler(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
var
  i: Integer;
  card: TEkronCard;
  cardLeft: Integer;
begin
  if Sender = nil then ;
  if Shift = [] then ;
  if (Button <> mbLeft) or (not Assigned(FEngine)) then Exit;
  if FEngine.ActivePlayer <> FEngine.FPlayer1 then Exit; // not your turn

  // Hand row: click a card to play it (Main phase only)
  if (FEngine.CurrentPhase = gpMain) and
     (Y >= HAND_Y) and (Y <= HAND_Y + CARD_HEIGHT) then
  begin
    for i := 0 to FEngine.FPlayer1.Hand.Count - 1 do
    begin
      cardLeft := ROW_LEFT + i * CARD_SPACING;
      if (X >= cardLeft) and (X <= cardLeft + CARD_WIDTH) then
      begin
        card := FEngine.FPlayer1.Hand.Cards[i];
        if FEngine.FPlayer1.CanPlayCard(card) then
        begin
          FEngine.FPlayer1.PlayCard(card);
          SetMessage(Format('Played %s.', [card.Name]));
        end
        else
          SetMessage(Format('Cannot play %s (needs %d mana, you have %d).',
            [card.Name, card.Cost, FEngine.FPlayer1.Mana]));
        Invalidate;
        Exit;
      end;
    end;
  end;

  // Player play area: click a card to declare it as an attacker (Combat phase only)
  if (FEngine.CurrentPhase = gpCombat) and
     (FEngine.CombatSystem.State = csSelectingAttacker) and
     (Y >= PLAYER_PLAY_Y) and (Y <= PLAYER_PLAY_Y + CARD_HEIGHT) then
  begin
    for i := 0 to FEngine.FPlayer1.PlayArea.Count - 1 do
    begin
      cardLeft := ROW_LEFT + i * CARD_SPACING;
      if (X >= cardLeft) and (X <= cardLeft + CARD_WIDTH) then
      begin
        card := FEngine.FPlayer1.PlayArea.Cards[i];
        if FEngine.CombatSystem.CanDeclareAttacker(card) then
        begin
          FEngine.CombatSystem.DeclareAttacker(card);
          SetMessage(Format('%s is attacking!', [card.Name]));
        end
        else
          SetMessage(Format('%s cannot attack right now.', [card.Name]));
        Invalidate;
        Exit;
      end;
    end;
  end;
end;

procedure TfrmEkronCCG.btnNewGameClick(Sender: TObject);
begin
  if Sender = nil then ;
  StartNewGame;
end;

procedure TfrmEkronCCG.btnNextPhaseClick(Sender: TObject);
begin
  if Sender = nil then ;
  if not Assigned(FEngine) then Exit;

  FEngine.NextPhase;
  case FEngine.CurrentPhase of
    gpMain:   SetMessage('Main phase - click cards in your hand to play them.');
    gpCombat: SetMessage('Combat phase - click your cards to declare attackers.');
    gpEnd:    SetMessage('End phase - click End Turn to pass to your opponent.');
  end;
  Invalidate;
end;

procedure TfrmEkronCCG.btnEndTurnClick(Sender: TObject);
begin
  if Sender = nil then ;
  if not Assigned(FEngine) then Exit;

  FEngine.EndTurn;
  SetMessage('Your turn - Draw phase. Click Next Phase to continue.');
  CheckGameOver;
  Invalidate;
end;

end.
