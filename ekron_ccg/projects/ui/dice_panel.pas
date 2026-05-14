unit DicePanel;
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils, Controls, StdCtrls, Dice, SDL_Audio;
type
  TDicePanel = class(TGroupBox)
  private
    BtnRoll: TButton;
    L1, L2, LTotal: TLabel;
    procedure RollClicked(Sender: TObject);
  public
    constructor Create(AOwner: TComponent); override;
  end;
implementation
constructor TDicePanel.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Caption := 'Dice Roll (2D6)';
  SetBounds(0,0,220,150);
  BtnRoll := TButton.Create(Self);
  BtnRoll.Parent := Self;
  BtnRoll.Caption := 'Roll Dice';
  BtnRoll.SetBounds(60,20,100,30);
  BtnRoll.OnClick := @RollClicked;
  L1 := TLabel.Create(Self); L1.Parent := Self; L1.Top := 65; L1.Caption := 'Die 1: -';
  L2 := TLabel.Create(Self); L2.Parent := Self; L2.Top := 85; L2.Caption := 'Die 2: -';
  LTotal := TLabel.Create(Self); LTotal.Parent := Self; LTotal.Top := 110;
  LTotal.Font.Style := [fsBold]; LTotal.Caption := 'Total: -';
end;
procedure TDicePanel.RollClicked(Sender: TObject);
var R: TDiceResult;
begin
  R := Roll2D6;
  L1.Caption := 'Die 1: ' + IntToStr(R.D1);
  L2.Caption := 'Die 2: ' + IntToStr(R.D2);
  LTotal.Caption := 'Total: ' + IntToStr(R.Total);
  SDLAudio_PlayDice;
end;
end.