program ccg_sdl;

{$mode objfpc}{$H+}
{$DEFINE USE_SDL2}

// macOS deployment target:
// set this in Lazarus -> Project Options -> Compiler Options -> Custom Options:
//   -WM11.0
// (or pass -k-macosx_version_min -k11.0 via Linking -> Pass options to the linker)


uses
  {$IFDEF UNIX}
  cthreads,
  {$ENDIF}
  SDL2, SDL2_ttf,
  Classes, SysUtils, IniFiles,
  EkronGame, EkronMobileUI, EkronCombat, EkronDice,
  unit_ui, unit_db, unit_screens, udp_server, udp_client, udp_client;

const
  WINDOW_WIDTH  = 800;
  WINDOW_HEIGHT = 600;
  WINDOW_TITLE  = 'Ekron Customizable Card Game';
  FONT_PATH     = '/System/Library/Fonts/Helvetica.ttc';  // macOS system font
  CONFIG_PATH   = 'config.ini';

type
  TAppPhase = (apAuth, apGame);

  { Wrapper class so we can use a `procedure ... of object` callback
    from unit_screens.TApp.OnLoginSuccess. }
  TAppController = class
    procedure HandleLoginSuccess(const User: TUserInfo);
  end;

var
  window:      PSDL_Window;
  renderer:    PSDL_Renderer;
  mobileUI:    TEkronMobileUI;
  authApp:     TApp;
  db:          TGameDB;
  font, smallFont, bigFont: PTTF_Font;
  controller:  TAppController;

  phase:       TAppPhase;
  running:     Boolean;
  event:       TSDL_Event;
  currentUser: TUserInfo;

  lastTime, currentTime: UInt32;
  deltaTime: Double;

procedure InitializeSDL;
begin
  if SDL_Init(SDL_INIT_VIDEO) < 0 then
  begin
    WriteLn('SDL initialization failed: ', SDL_GetError());
    Halt(1);
  end;

  if TTF_Init() < 0 then
  begin
    WriteLn('SDL_ttf initialization failed: ', TTF_GetError());
    Halt(1);
  end;

  window := SDL_CreateWindow(
    WINDOW_TITLE,
    SDL_WINDOWPOS_CENTERED,
    SDL_WINDOWPOS_CENTERED,
    WINDOW_WIDTH,
    WINDOW_HEIGHT,
    SDL_WINDOW_SHOWN or SDL_WINDOW_ALLOW_HIGHDPI
  );

  if window = nil then
  begin
    WriteLn('Window creation failed: ', SDL_GetError());
    SDL_Quit();
    Halt(1);
  end;

  renderer := SDL_CreateRenderer(window, -1,
                SDL_RENDERER_ACCELERATED or SDL_RENDERER_PRESENTVSYNC);
  if renderer = nil then
  begin
    WriteLn('Renderer creation failed: ', SDL_GetError());
    SDL_DestroyWindow(window);
    SDL_Quit();
    Halt(1);
  end;

  // Fonts used by the auth UI (Ekron's UI loads its own as before).
  font      := TTF_OpenFont(FONT_PATH, 18);
  smallFont := TTF_OpenFont(FONT_PATH, 14);
  bigFont   := TTF_OpenFont(FONT_PATH, 28);
  if (font = nil) or (smallFont = nil) or (bigFont = nil) then
  begin
    WriteLn('Font load failed (', FONT_PATH, '): ', TTF_GetError());
    SDL_DestroyRenderer(renderer);
    SDL_DestroyWindow(window);
    TTF_Quit();
    SDL_Quit();
    Halt(1);
  end;

  WriteLn('SDL initialized successfully');
end;

procedure InitializeDatabase;
begin
  try
    db := TGameDB.Create(CONFIG_PATH);
    WriteLn('Connected to MySQL.');
  except
    on E: Exception do
    begin
      WriteLn('Cannot connect to MySQL: ', E.Message);
      Halt(1);
    end;
  end;
end;

procedure EnterAuthPhase;
begin
  if Assigned(mobileUI) then
  begin
    mobileUI.Free;
    mobileUI := nil;
  end;
  if Assigned(authApp) then authApp.Reset;
  phase := apAuth;
  SDL_SetWindowTitle(window, PChar(WINDOW_TITLE + ' - Sign in'));
  SDL_StartTextInput;
  WriteLn('Auth phase.');
end;

procedure EnterGamePhase;
begin
  SDL_StopTextInput;
  if not Assigned(mobileUI) then
    mobileUI := TEkronMobileUI.Create(renderer, WINDOW_WIDTH, WINDOW_HEIGHT,
                                      FONT_PATH);
  mobileUI.InitializeGame;
  phase := apGame;
  SDL_SetWindowTitle(window,
    PChar(WINDOW_TITLE + ' - ' + currentUser.Username));
  WriteLn('Game phase: user=', currentUser.Username,
          ' (id=', currentUser.Id, ')');
end;

procedure TAppController.HandleLoginSuccess(const User: TUserInfo);
begin
  currentUser := User;
  EnterGamePhase;
end;

procedure Cleanup;
begin
  if Assigned(mobileUI)    then mobileUI.Free;
  if Assigned(authApp)     then authApp.Free;
  if Assigned(controller)  then controller.Free;
  if Assigned(db)          then db.Free;

  if font      <> nil then TTF_CloseFont(font);
  if smallFont <> nil then TTF_CloseFont(smallFont);
  if bigFont   <> nil then TTF_CloseFont(bigFont);

  if renderer <> nil then SDL_DestroyRenderer(renderer);
  if window   <> nil then SDL_DestroyWindow(window);

  TTF_Quit();
  SDL_Quit();
end;

procedure HandleEvents;
begin
  while SDL_PollEvent(@event) <> 0 do
  begin
    case event.type_ of
      SDL_QUITEV:
        running := False;

      SDL_KEYDOWN:
        begin
          // ESC always quits
          if event.key.keysym.sym = SDLK_ESCAPE then
            running := False
          else if phase = apAuth then
            authApp.HandleKeyDown(event.key.keysym.sym)
          else
          begin
            case event.key.keysym.sym of
              SDLK_n: mobileUI.InitializeGame;  // new game
              SDLK_l: EnterAuthPhase;           // logout
            end;
          end;
        end;

      SDL_TEXTINPUT:
        if phase = apAuth then
          authApp.HandleTextInput(StrPas(PChar(@event.text.text[0])));

      SDL_MOUSEBUTTONDOWN:
        if event.button.button = SDL_BUTTON_LEFT then
        begin
          if phase = apAuth then
            authApp.HandleMouseDown(event.button.x, event.button.y)
          else
            mobileUI.HandleTouchDown(event.button.x, event.button.y);
        end;

      SDL_MOUSEBUTTONUP:
        if event.button.button = SDL_BUTTON_LEFT then
        begin
          if phase = apAuth then
            authApp.HandleMouseUp(event.button.x, event.button.y)
          else
            mobileUI.HandleTouchUp(event.button.x, event.button.y);
        end;

      SDL_MOUSEMOTION:
        begin
          if phase = apAuth then
            authApp.HandleMouseMotion(event.motion.x, event.motion.y)
          else if (event.motion.state and SDL_BUTTON_LMASK) <> 0 then
            mobileUI.HandleTouchMove(event.motion.x, event.motion.y);
        end;
    end;
  end;
end;

procedure Update(deltaTime: Double);
begin
  if phase = apGame then
    mobileUI.Update(deltaTime);
end;

procedure Render;
begin
  if phase = apAuth then
    authApp.Render
  else
    mobileUI.Render;
end;

begin
  WriteLn('Starting Ekron Card Game with SDL2...');

  InitializeSDL;
  InitializeDatabase;

  try
    // Auth UI + controller (handoff to the game on successful login)
    controller := TAppController.Create;
    authApp    := TApp.Create(renderer, font, smallFont, bigFont, db,
                              WINDOW_WIDTH, WINDOW_HEIGHT);
    authApp.OnLoginSuccess := @controller.HandleLoginSuccess;

    EnterAuthPhase;     // start at login screen, game launches after sign-in

    running  := True;
    lastTime := SDL_GetTicks();

    // Main game loop
    while running do
    begin
      currentTime := SDL_GetTicks();
      deltaTime   := (currentTime - lastTime) / 1000.0;
      lastTime    := currentTime;

      HandleEvents;
      Update(deltaTime);
      Render;

      // Cap frame rate to ~60 FPS
      SDL_Delay(16);
    end;

  finally
    Cleanup;
  end;

  WriteLn('Game terminated normally');
end.
