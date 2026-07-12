unit IntroReaderForm;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls;

type

  { TfrmIntroReader }

  TfrmIntroReader = class(TForm)
    procedure FormCreate(Sender: TObject);
  public
    constructor Create(TheOwner: TComponent); override;
  private
    FPageIndex: Integer;

    memoText: TMemo;
    lblPageNum: TLabel;
    btnNext: TButton;

    procedure ShowPage(AIndex: Integer);
    procedure btnNextClick(Sender: TObject);
  public
  end;

implementation

{$I kingekronintro.inc}

{ TfrmIntroReader }

constructor TfrmIntroReader.Create(TheOwner: TComponent);
begin
  // This form has no .lfm resource, so the resource-loading inherited
  // Create would fail under RequireDerivedFormResource - CreateNew skips
  // that and also means OnCreate is never wired, so call FormCreate
  // directly here instead.
  CreateNew(TheOwner);
  FormCreate(Self);
end;

procedure TfrmIntroReader.FormCreate(Sender: TObject);
begin
  if Sender = nil then ;

  Caption := 'Ekron Old Lands - ' + IntroTitle;
  Width := 720;
  Height := 520;
  Position := poScreenCenter;
  Color := clBlack;

  memoText := TMemo.Create(Self);
  memoText.Parent := Self;
  memoText.SetBounds(20, 20, 680, 420);
  memoText.ReadOnly := True;
  memoText.ScrollBars := ssVertical;
  memoText.WordWrap := True;
  memoText.Font.Size := 12;
  memoText.Color := clBlack;
  memoText.Font.Color := clWhite;

  lblPageNum := TLabel.Create(Self);
  lblPageNum.Parent := Self;
  lblPageNum.SetBounds(20, 450, 300, 20);
  lblPageNum.Font.Color := clWhite;

  btnNext := TButton.Create(Self);
  btnNext.Parent := Self;
  btnNext.Caption := 'Next';
  btnNext.SetBounds(600, 445, 100, 32);
  btnNext.OnClick := @btnNextClick;

  FPageIndex := 0;
  ShowPage(FPageIndex);
end;

procedure TfrmIntroReader.ShowPage(AIndex: Integer);
begin
  memoText.Text := IntroPages[AIndex];
  lblPageNum.Caption := Format('Page %d / %d', [AIndex + 1, IntroPageCount]);
  if AIndex = IntroPageCount - 1 then
    btnNext.Caption := 'Continue'
  else
    btnNext.Caption := 'Next';
end;

procedure TfrmIntroReader.btnNextClick(Sender: TObject);
begin
  if Sender = nil then ;
  if FPageIndex < IntroPageCount - 1 then
  begin
    Inc(FPageIndex);
    ShowPage(FPageIndex);
  end
  else
    ModalResult := mrOK;
end;

end.
