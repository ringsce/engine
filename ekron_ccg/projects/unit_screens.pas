unit unit_screens;
{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, SDL2, SDL2_ttf,
  unit_ui, unit_db;

type
  TScreenKind = (skLogin, skRegister, skHome);

  { Fired when login or registration succeeds. The main program uses this
    to leave the auth phase and start the game with the authenticated user. }
  TLoginSuccessEvent = procedure(const User: TUserInfo) of object;

  TApp = class
  private
    FRen:        PSDL_Renderer;
    FFont:       PTTF_Font;     // body
    FSmallFont:  PTTF_Font;     // labels
    FBigFont:    PTTF_Font;     // title
    FDB:         TGameDB;

    FWinW, FWinH: Integer;

    FScreen:     TScreenKind;
    FUser:       TUserInfo;
    FMessage:    string;
    FMessageOk:  Boolean;

    FOnLoginSuccess: TLoginSuccessEvent;

    // login widgets
    FLogEmail, FLogPass: TTextBox;
    FBtnLogin, FBtnGoReg: TButton;

    // register widgets
    FRegEmail, FRegUser, FRegPass, FRegConfirm: TTextBox;
    FBtnRegister, FBtnGoLogin: TButton;

    // home widgets (used only if no OnLoginSuccess callback is set)
    FBtnLogout: TButton;

    procedure LayoutLogin;
    procedure LayoutRegister;
    procedure LayoutHome;

    procedure SetMessage(const Msg: string; Ok: Boolean);
    procedure FocusOnly(const Boxes: array of PTextBox; Target: PTextBox);
    procedure GotoScreen(s: TScreenKind);
    procedure HandleClickLogin(mx, my: Integer);
    procedure HandleClickRegister(mx, my: Integer);
    procedure HandleClickHome(mx, my: Integer);
    function  FocusedBox: PTextBox;

    procedure DoLogin;
    procedure DoRegister;
    procedure DoLogout;
    procedure FireSuccess;

    procedure RenderLogin;
    procedure RenderRegister;
    procedure RenderHome;
  public
    constructor Create(Ren: PSDL_Renderer; Font, SmallFont, BigFont: PTTF_Font;
                       DB: TGameDB; WinW, WinH: Integer);
    destructor  Destroy; override;

    procedure HandleMouseMotion(mx, my: Integer);
    procedure HandleMouseDown(mx, my: Integer);
    procedure HandleMouseUp(mx, my: Integer);
    procedure HandleKeyDown(Key: TSDL_Keycode);
    procedure HandleTextInput(const s: string);
    procedure Render;

    procedure Reset;   // back to a clean login screen (for logout)

    property OnLoginSuccess: TLoginSuccessEvent
             read FOnLoginSuccess write FOnLoginSuccess;
    property CurrentUser: TUserInfo read FUser;
  end;

implementation

constructor TApp.Create(Ren: PSDL_Renderer; Font, SmallFont, BigFont: PTTF_Font;
                       DB: TGameDB; WinW, WinH: Integer);
begin
  inherited Create;
  FRen        := Ren;
  FFont       := Font;
  FSmallFont  := SmallFont;
  FBigFont    := BigFont;
  FDB         := DB;
  FWinW       := WinW;
  FWinH       := WinH;
  FScreen     := skLogin;
  FMessage    := '';
  FMessageOk  := False;
  FOnLoginSuccess := nil;

  LayoutLogin;
  LayoutRegister;
  LayoutHome;

  FLogEmail.Focused := True;
end;

destructor TApp.Destroy;
begin
  inherited;
end;

procedure TApp.SetMessage(const Msg: string; Ok: Boolean);
begin
  FMessage   := Msg;
  FMessageOk := Ok;
end;

procedure TApp.LayoutLogin;
const
  W = 360;
var
  cx, y: Integer;
begin
  cx := (FWinW - W) div 2;
  y  := Trunc(FWinH * 0.30);

  FLogEmail := MakeTextBox(cx, y, W, 40, 'Email',
                           'you@example.com', False, 190);
  Inc(y, 80);
  FLogPass  := MakeTextBox(cx, y, W, 40, 'Password',
                           'Enter your password', True, 64);

  Inc(y, 80);
  FBtnLogin  := MakeButton(cx, y, W, 44, 'Log in');

  Inc(y, 56);
  FBtnGoReg  := MakeButton(cx, y, W, 34, 'Create new account');
end;

procedure TApp.LayoutRegister;
const
  W = 360;
var
  cx, y: Integer;
begin
  cx := (FWinW - W) div 2;
  y  := Trunc(FWinH * 0.18);

  FRegEmail   := MakeTextBox(cx, y, W, 38, 'Email',
                             'you@example.com', False, 190);
  Inc(y, 64);
  FRegUser    := MakeTextBox(cx, y, W, 38, 'Username',
                             'pick a display name', False, 64);
  Inc(y, 64);
  FRegPass    := MakeTextBox(cx, y, W, 38, 'Password',
                             'min 6 characters', True, 64);
  Inc(y, 64);
  FRegConfirm := MakeTextBox(cx, y, W, 38, 'Confirm password',
                             'repeat password', True, 64);

  Inc(y, 60);
  FBtnRegister := MakeButton(cx, y, W, 42, 'Register');

  Inc(y, 52);
  FBtnGoLogin  := MakeButton(cx, y, W, 32, 'Back to login');
end;

procedure TApp.LayoutHome;
begin
  FBtnLogout := MakeButton(FWinW - 130, 20, 110, 36, 'Log out');
end;

procedure TApp.FocusOnly(const Boxes: array of PTextBox; Target: PTextBox);
var
  i: Integer;
begin
  for i := Low(Boxes) to High(Boxes) do
    Boxes[i]^.Focused := (Boxes[i] = Target);
end;

function TApp.FocusedBox: PTextBox;
begin
  Result := nil;
  case FScreen of
    skLogin:
      if FLogEmail.Focused then Result := @FLogEmail
      else if FLogPass.Focused then Result := @FLogPass;
    skRegister:
      if FRegEmail.Focused then Result := @FRegEmail
      else if FRegUser.Focused then Result := @FRegUser
      else if FRegPass.Focused then Result := @FRegPass
      else if FRegConfirm.Focused then Result := @FRegConfirm;
  end;
end;

procedure TApp.GotoScreen(s: TScreenKind);
begin
  FScreen := s;
  FMessage := '';
  // clear sensitive fields on screen change
  FLogPass.Text     := '';
  FRegPass.Text     := '';
  FRegConfirm.Text  := '';
  case s of
    skLogin:    FocusOnly([@FLogEmail, @FLogPass], @FLogEmail);
    skRegister: FocusOnly([@FRegEmail, @FRegUser, @FRegPass, @FRegConfirm],
                          @FRegEmail);
    skHome:
      begin
        FLogEmail.Focused := False; FLogPass.Focused := False;
        FRegEmail.Focused := False; FRegUser.Focused := False;
        FRegPass.Focused  := False; FRegConfirm.Focused := False;
      end;
  end;
end;

procedure TApp.Reset;
begin
  FLogEmail.Text := '';
  FLogPass.Text  := '';
  FRegEmail.Text := '';
  FRegUser.Text  := '';
  FRegPass.Text  := '';
  FRegConfirm.Text := '';
  FillChar(FUser, SizeOf(FUser), 0);
  GotoScreen(skLogin);
end;

procedure TApp.FireSuccess;
begin
  if Assigned(FOnLoginSuccess) then
    FOnLoginSuccess(FUser)
  else
    GotoScreen(skHome);   // standalone fallback
end;

{ ----- input handling ------------------------------------------ }

procedure TApp.HandleMouseMotion(mx, my: Integer);
begin
  case FScreen of
    skLogin:
      begin
        FBtnLogin.Hovered  := PointInRect(mx, my, FBtnLogin.Rect);
        FBtnGoReg.Hovered  := PointInRect(mx, my, FBtnGoReg.Rect);
      end;
    skRegister:
      begin
        FBtnRegister.Hovered := PointInRect(mx, my, FBtnRegister.Rect);
        FBtnGoLogin.Hovered  := PointInRect(mx, my, FBtnGoLogin.Rect);
      end;
    skHome:
      FBtnLogout.Hovered := PointInRect(mx, my, FBtnLogout.Rect);
  end;
end;

procedure TApp.HandleMouseDown(mx, my: Integer);
begin
  case FScreen of
    skLogin:
      begin
        if PointInRect(mx, my, FBtnLogin.Rect) then FBtnLogin.Pressed := True;
        if PointInRect(mx, my, FBtnGoReg.Rect) then FBtnGoReg.Pressed := True;
      end;
    skRegister:
      begin
        if PointInRect(mx, my, FBtnRegister.Rect) then FBtnRegister.Pressed := True;
        if PointInRect(mx, my, FBtnGoLogin.Rect)  then FBtnGoLogin.Pressed  := True;
      end;
    skHome:
      if PointInRect(mx, my, FBtnLogout.Rect) then FBtnLogout.Pressed := True;
  end;
end;

procedure TApp.HandleMouseUp(mx, my: Integer);
begin
  FBtnLogin.Pressed    := False;
  FBtnGoReg.Pressed    := False;
  FBtnRegister.Pressed := False;
  FBtnGoLogin.Pressed  := False;
  FBtnLogout.Pressed   := False;

  case FScreen of
    skLogin:    HandleClickLogin(mx, my);
    skRegister: HandleClickRegister(mx, my);
    skHome:     HandleClickHome(mx, my);
  end;
end;

procedure TApp.HandleClickLogin(mx, my: Integer);
begin
  if PointInRect(mx, my, FLogEmail.Rect) then
    FocusOnly([@FLogEmail, @FLogPass], @FLogEmail)
  else if PointInRect(mx, my, FLogPass.Rect) then
    FocusOnly([@FLogEmail, @FLogPass], @FLogPass)
  else if PointInRect(mx, my, FBtnLogin.Rect) then
    DoLogin
  else if PointInRect(mx, my, FBtnGoReg.Rect) then
    GotoScreen(skRegister);
end;

procedure TApp.HandleClickRegister(mx, my: Integer);
begin
  if PointInRect(mx, my, FRegEmail.Rect) then
    FocusOnly([@FRegEmail, @FRegUser, @FRegPass, @FRegConfirm], @FRegEmail)
  else if PointInRect(mx, my, FRegUser.Rect) then
    FocusOnly([@FRegEmail, @FRegUser, @FRegPass, @FRegConfirm], @FRegUser)
  else if PointInRect(mx, my, FRegPass.Rect) then
    FocusOnly([@FRegEmail, @FRegUser, @FRegPass, @FRegConfirm], @FRegPass)
  else if PointInRect(mx, my, FRegConfirm.Rect) then
    FocusOnly([@FRegEmail, @FRegUser, @FRegPass, @FRegConfirm], @FRegConfirm)
  else if PointInRect(mx, my, FBtnRegister.Rect) then
    DoRegister
  else if PointInRect(mx, my, FBtnGoLogin.Rect) then
    GotoScreen(skLogin);
end;

procedure TApp.HandleClickHome(mx, my: Integer);
begin
  if PointInRect(mx, my, FBtnLogout.Rect) then DoLogout;
end;

procedure TApp.HandleKeyDown(Key: TSDL_Keycode);
var
  Box: PTextBox;
begin
  Box := FocusedBox;
  case Key of
    SDLK_BACKSPACE:
      if Box <> nil then TextBoxBackspace(Box^);
    SDLK_RETURN, SDLK_KP_ENTER:
      case FScreen of
        skLogin:    DoLogin;
        skRegister: DoRegister;
      end;
    SDLK_TAB:
      case FScreen of
        skLogin:
          if FLogEmail.Focused then
            FocusOnly([@FLogEmail, @FLogPass], @FLogPass)
          else
            FocusOnly([@FLogEmail, @FLogPass], @FLogEmail);
        skRegister:
          if FRegEmail.Focused then
            FocusOnly([@FRegEmail, @FRegUser, @FRegPass, @FRegConfirm], @FRegUser)
          else if FRegUser.Focused then
            FocusOnly([@FRegEmail, @FRegUser, @FRegPass, @FRegConfirm], @FRegPass)
          else if FRegPass.Focused then
            FocusOnly([@FRegEmail, @FRegUser, @FRegPass, @FRegConfirm], @FRegConfirm)
          else
            FocusOnly([@FRegEmail, @FRegUser, @FRegPass, @FRegConfirm], @FRegEmail);
      end;
  end;
end;

procedure TApp.HandleTextInput(const s: string);
var
  Box: PTextBox;
begin
  Box := FocusedBox;
  if Box <> nil then TextBoxAppend(Box^, s);
end;

{ ----- actions ------------------------------------------------- }

procedure TApp.DoLogin;
var
  Res:    TAuthResult;
  ErrMsg: string;
begin
  if FDB = nil then
  begin
    SetMessage('No database connection (running offline).', False);
    Exit;
  end;
  Res := FDB.LoginUser(Trim(FLogEmail.Text), FLogPass.Text, FUser, ErrMsg);
  if Res = arOk then
  begin
    SetMessage('', True);
    FireSuccess;
  end
  else
    SetMessage(ErrMsg, False);
end;

procedure TApp.DoRegister;
var
  Res:    TAuthResult;
  ErrMsg: string;
begin
  if FRegPass.Text <> FRegConfirm.Text then
  begin
    SetMessage('Passwords do not match.', False);
    Exit;
  end;

  if FDB = nil then
  begin
    SetMessage('No database connection (running offline).', False);
    Exit;
  end;

  Res := FDB.RegisterUser(Trim(FRegEmail.Text),
                          Trim(FRegUser.Text),
                          FRegPass.Text, FUser, ErrMsg);
  if Res = arOk then
  begin
    SetMessage('', True);
    FireSuccess;
  end
  else
    SetMessage(ErrMsg, False);
end;

procedure TApp.DoLogout;
begin
  Reset;
end;

{ ----- rendering ----------------------------------------------- }

procedure TApp.Render;
begin
  SDL_SetRenderDrawColor(FRen, 18, 20, 26, 255);
  SDL_RenderClear(FRen);
  case FScreen of
    skLogin:    RenderLogin;
    skRegister: RenderRegister;
    skHome:     RenderHome;
  end;
  SDL_RenderPresent(FRen);
end;

procedure TApp.RenderLogin;
var
  R: TSDL_Rect;
  C: TUIColor;
begin
  R := MakeRect(0, Trunc(FWinH * 0.10), FWinW, 60);
  DrawTextCentered(FRen, FBigFont, 'Ekron CCG  -  Sign in', R,
                   MakeColor(235,235,245));

  DrawTextBox(FRen, FFont, FSmallFont, FLogEmail);
  DrawTextBox(FRen, FFont, FSmallFont, FLogPass);
  DrawButton(FRen, FFont, FBtnLogin);
  DrawButton(FRen, FFont, FBtnGoReg);

  if FMessage <> '' then
  begin
    if FMessageOk then C := MakeColor(120,210,140)
                  else C := MakeColor(230,120,120);
    R := MakeRect(0, FWinH - 50, FWinW, 30);
    DrawTextCentered(FRen, FFont, FMessage, R, C);
  end;
end;

procedure TApp.RenderRegister;
var
  R: TSDL_Rect;
  C: TUIColor;
begin
  R := MakeRect(0, 30, FWinW, 60);
  DrawTextCentered(FRen, FBigFont, 'Ekron CCG  -  Create account', R,
                   MakeColor(235,235,245));

  DrawTextBox(FRen, FFont, FSmallFont, FRegEmail);
  DrawTextBox(FRen, FFont, FSmallFont, FRegUser);
  DrawTextBox(FRen, FFont, FSmallFont, FRegPass);
  DrawTextBox(FRen, FFont, FSmallFont, FRegConfirm);
  DrawButton(FRen, FFont, FBtnRegister);
  DrawButton(FRen, FFont, FBtnGoLogin);

  if FMessage <> '' then
  begin
    if FMessageOk then C := MakeColor(120,210,140)
                  else C := MakeColor(230,120,120);
    R := MakeRect(0, FWinH - 28, FWinW, 22);
    DrawTextCentered(FRen, FFont, FMessage, R, C);
  end;
end;

procedure TApp.RenderHome;
var
  R: TSDL_Rect;
begin
  R := MakeRect(0, Trunc(FWinH * 0.33), FWinW, 60);
  DrawTextCentered(FRen, FBigFont,
                   Format('Welcome, %s!', [FUser.Username]),
                   R, MakeColor(235,235,245));

  R := MakeRect(0, Trunc(FWinH * 0.45), FWinW, 30);
  DrawTextCentered(FRen, FFont,
                   Format('Logged in as %s  (user id %d)',
                          [FUser.Email, FUser.Id]),
                   R, MakeColor(170,175,185));

  DrawButton(FRen, FFont, FBtnLogout);
end;

end.
