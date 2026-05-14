unit SolitaireForm;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, StdCtrls, ExtCtrls,
  CardEngine; // your existing card engine

type

  { TfrmSolitaire }

  TfrmSolitaire = class(TForm)
    btnNewGame: TButton;
    pnlGameArea: TPanel;
    lblStatus: TLabel;
    procedure btnNewGameClick(Sender: TObject);
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
  private
    FEngine: TCardGameEngine;
    FStockPile: TCardPile;
    FWastePile: TCardPile;
    FTableau: array[0..6] of TCardPile;

    procedure StartNewGame;
    procedure DealInitialLayout;
    procedure RenderGame;
    procedure CardClicked(Sender: TObject);
    function CanPlaceOnTableau(Card, Target: TCard): Boolean;
    function CanPlaceOnFoundation(Card, Target: TCard): Boolean;
  end;

var
  frmSolitaire: TfrmSolitaire;

procedure DrawCardCustom(ACard: TCard); // same renderer you use

implementation

{$R *.lfm}

const
  CARD_WIDTH = 71;
  CARD_HEIGHT = 96;
  SPACING_X = 95;
  SPACING_Y = 28;
  STOCK_X = 30;
  STOCK_Y = 30;
  WASTE_X = 150;
  WASTE_Y = 30;
  TABLEAU_Y = 160;

{ TfrmSolitaire }

procedure TfrmSolitaire.FormCreate(Sender: TObject);
begin
  Caption := 'Solitaire (Klondike)';
  Width := 900;
  Height := 650;
  Position := poScreenCenter;

  pnlGameArea.Align := alClient;
  pnlGameArea.Color := clGreen;
  pnlGameArea.BevelOuter := bvNone;

  btnNewGame.Parent := pnlGameArea;
  btnNewGame.Caption := 'New Game';
  btnNewGame.Left := 750;
  btnNewGame.Top := 20;
  btnNewGame.Width := 100;

  lblStatus.Parent := pnlGameArea;
  lblStatus.Left := 300;
  lblStatus.Top := 40;
  lblStatus.Font.Size := 14;
  lblStatus.Font.Style := [fsBold];
  lblStatus.Caption := 'Click "New Game"';

  FEngine := TCardGameEngine.Create(pnlGameArea);
end;

procedure TfrmSolitaire.FormDestroy(Sender: TObject);
begin
  FEngine.Free;
end;

procedure TfrmSolitaire.btnNewGameClick(Sender: TObject);
begin
  StartNewGame;
end;

procedure TfrmSolitaire.StartNewGame;
var
  i: Integer;
begin
  pnlGameArea.DestroyComponents;
  lblStatus.Parent := pnlGameArea;
  btnNewGame.Parent := pnlGameArea;

  FEngine.NewGame;

  FStockPile := FEngine.CreatePile('Stock');
  FWastePile := FEngine.CreatePile('Waste');

  for i := 0 to 6 do
    FTableau[i] := FEngine.CreatePile('Tableau' + IntToStr(i));

  // Fill stock with all cards
  while FEngine.Deck.CardsRemaining > 0 do
    FStockPile.AddCard(FEngine.Deck.Draw);

  DealInitialLayout;
  RenderGame;
end;

procedure TfrmSolitaire.DealInitialLayout;
var
  i, j: Integer;
begin
  // Deal increasing cards to tableau piles
  for i := 0 to 6 do
    for j := 0 to i do
    begin
      FEngine.DealCard(FStockPile, FTableau[i], j = i); // only last card face up
    end;
end;

procedure TfrmSolitaire.CardClicked(Sender: TObject);
var
  Card: TCard;
begin
  if not (Sender is TImage) then Exit;
  Card := TCard(TImage(Sender).Tag);
  if not Assigned(Card) then Exit;

  // Clicking on stock → move one to waste
  if Card.ParentPile = FStockPile then
  begin
    if FStockPile.Count > 0 then
    begin
      FEngine.DealCard(FStockPile, FWastePile, True);
      RenderGame;
    end
    else
    begin
      // recycle waste
      while FWastePile.Count > 0 do
      begin
        FWastePile.Cards[FWastePile.Count-1].FaceUp := False;
        FStockPile.AddCard(FWastePile.RemoveTop);
      end;
      RenderGame;
    end;
  end;
end;

procedure TfrmSolitaire.RenderGame;
var
  i, j: Integer;
  Card: TCard;
begin
  // STOCK
  if FStockPile.Count > 0 then
  begin
    Card := FStockPile.TopCard;
    if not Assigned(Card.Image) then
    begin
      Card.Image := TImage.Create(pnlGameArea);
      Card.Image.Parent := pnlGameArea;
      Card.Image.Width := CARD_WIDTH;
      Card.Image.Height := CARD_HEIGHT;
      Card.Image.Tag := PtrInt(Card);
      Card.Image.OnClick := @CardClicked;
    end;
    Card.Image.Left := STOCK_X;
    Card.Image.Top := STOCK_Y;
    Card.Image.Visible := True;
    DrawCardCustom(Card);
  end;

  // WASTE
  if FWastePile.Count > 0 then
  begin
    Card := FWastePile.TopCard;
    if not Assigned(Card.Image) then
    begin
      Card.Image := TImage.Create(pnlGameArea);
      Card.Image.Parent := pnlGameArea;
      Card.Image.Width := CARD_WIDTH;
      Card.Image.Height := CARD_HEIGHT;
      Card.Image.Tag := PtrInt(Card);
      Card.Image.OnClick := @CardClicked;
    end;
    Card.Image.Left := WASTE_X;
    Card.Image.Top := WASTE_Y;
    Card.Image.Visible := True;
    DrawCardCustom(Card);
  end;

  // TABLEAU
  for i := 0 to 6 do
    for j := 0 to FTableau[i].Count - 1 do
    begin
      Card := FTableau[i].Cards[j];

      if not Assigned(Card.Image) then
      begin
        Card.Image := TImage.Create(pnlGameArea);
        Card.Image.Parent := pnlGameArea;
        Card.Image.Width := CARD_WIDTH;
        Card.Image.Height := CARD_HEIGHT;
        Card.Image.Tag := PtrInt(Card);
        Card.Image.OnClick := @CardClicked;
      end;

      Card.Image.Left := 30 + i * SPACING_X;
      Card.Image.Top := TABLEAU_Y + j * SPACING_Y;
      Card.Image.Visible := True;

      DrawCardCustom(Card);
    end;

  lblStatus.Caption := 'Solitaire Running';
end;

function TfrmSolitaire.CanPlaceOnTableau(Card, Target: TCard): Boolean;
begin
  Result :=
    (Card.FaceUp) and
    (Target.FaceUp) and
    (Card.Color <> Target.Color) and
    (Card.GetValue = Target.GetValue - 1);
end;

function TfrmSolitaire.CanPlaceOnFoundation(Card, Target: TCard): Boolean;
begin
  Result :=
    (Card.FaceUp) and
    (Target.FaceUp) and
    (Card.Suit = Target.Suit) and
    (Card.GetValue = Target.GetValue + 1);
end;

end.

