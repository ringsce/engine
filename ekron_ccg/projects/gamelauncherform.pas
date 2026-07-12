unit GameLauncherForm;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls,
  BlackjackForm, SolitaireForm, EkronCCGForm;

type

  { TfrmGameLauncher }

  TfrmGameLauncher = class(TForm)
    procedure FormCreate(Sender: TObject);
  public
    constructor Create(TheOwner: TComponent); override;
  private
    btnBlackjack: TButton;
    btnSolitaire: TButton;
    btnEkronCCG: TButton;
    lblTitle: TLabel;

    procedure btnBlackjackClick(Sender: TObject);
    procedure btnSolitaireClick(Sender: TObject);
    procedure btnEkronCCGClick(Sender: TObject);
  public
  end;

implementation

{ TfrmGameLauncher }

constructor TfrmGameLauncher.Create(TheOwner: TComponent);
begin
  // This form has no .lfm resource, so the resource-loading inherited
  // Create would fail under RequireDerivedFormResource - CreateNew skips
  // that and also means OnCreate is never wired, so call FormCreate directly.
  CreateNew(TheOwner);
  FormCreate(Self);
end;

procedure TfrmGameLauncher.FormCreate(Sender: TObject);
begin
  if Sender = nil then ;

  Caption := 'Choose a Game';
  Width := 320;
  Height := 260;
  Position := poScreenCenter;
  BorderStyle := bsSingle;
  BorderIcons := [biSystemMenu, biMinimize];

  lblTitle := TLabel.Create(Self);
  lblTitle.Parent := Self;
  lblTitle.Caption := 'Which game would you like to play?';
  lblTitle.SetBounds(20, 20, 280, 20);

  btnBlackjack := TButton.Create(Self);
  btnBlackjack.Parent := Self;
  btnBlackjack.Caption := 'Ekron Old Lands';
  btnBlackjack.SetBounds(60, 60, 200, 36);
  btnBlackjack.OnClick := @btnBlackjackClick;

  btnSolitaire := TButton.Create(Self);
  btnSolitaire.Parent := Self;
  btnSolitaire.Caption := 'Solitaire';
  btnSolitaire.SetBounds(60, 110, 200, 36);
  btnSolitaire.OnClick := @btnSolitaireClick;

  btnEkronCCG := TButton.Create(Self);
  btnEkronCCG.Parent := Self;
  btnEkronCCG.Caption := 'Ekron CCG';
  btnEkronCCG.SetBounds(60, 160, 200, 36);
  btnEkronCCG.OnClick := @btnEkronCCGClick;
end;

procedure TfrmGameLauncher.btnBlackjackClick(Sender: TObject);
var
  frm: TfrmBlackjack;
begin
  if Sender = nil then ;
  frm := TfrmBlackjack.Create(Application);
  frm.Show;
end;

procedure TfrmGameLauncher.btnSolitaireClick(Sender: TObject);
var
  frm: TfrmSolitaire;
begin
  if Sender = nil then ;
  frm := TfrmSolitaire.Create(Application);
  frm.Show;
end;

procedure TfrmGameLauncher.btnEkronCCGClick(Sender: TObject);
var
  frm: TfrmEkronCCG;
begin
  if Sender = nil then ;
  frm := TfrmEkronCCG.Create(Application);
  frm.Show;
end;

end.
