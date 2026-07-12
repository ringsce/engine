program ccgapp;

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}
  cthreads,
  {$ENDIF}
  {$IFDEF HASAMIGA}
  athreads,
  {$ENDIF}
  Forms, BlackjackForm, CardEngine, EkronGame, SolitaireForm,
  EkronCCGForm, GameLauncherForm, IntroReaderForm
  { you can add units after this };

{$R *.res}

var
  frmLauncher: TfrmGameLauncher;
  frmIntro: TfrmIntroReader;

begin
  RequireDerivedFormResource:=True;
  Application.Scaled:=True;
  Application.Initialize;
  Application.CreateForm(TfrmGameLauncher, frmLauncher);

  frmIntro := TfrmIntroReader.Create(Application);
  try
    frmIntro.ShowModal;
  finally
    frmIntro.Free;
  end;

  Application.Run;
end.
