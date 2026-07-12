{ On Android the compiled game has to be a shared library exporting a plain
  C `SDL_main` entry point - SDL's Java/JNI glue (SDLActivity) loads
  libmain.so and calls into it by name on a background thread it manages.
  A plain `program` can't be turned into that just by passing -Xc; you get
  a correctly-named .so with no symbol SDLActivity can actually call.

  On iOS/Simulator we still need SDL_main, since SDL2 requires going
  through UIApplicationMain (checked at SDL_Init time - skip it and you
  get "Application didn't initialize properly..." at runtime), but this
  stays a `program`, not a `library`: an iOS app bundle's executable has
  to be a real Mach-O executable, not a dylib. So the UIApplicationMain
  bootstrap (SDL_UIKitRunApp, below) is called directly from this file's
  own program entry block, passing SDL_main as a plain function pointer -
  no separate C `main()` needed, which also avoids FPC's own `program`
  entry colliding with a hand-written one of our own.

  Every other platform keeps the ordinary `program` entry point. }
{$IFDEF ANDROID}
library ccg_sdl;
{$ELSE}
program ccg_sdl;
{$ENDIF}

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
  {$IF DEFINED(ANDROID) OR DEFINED(IOS) OR DEFINED(IPHONESIM)}
  ctypes,
  {$ENDIF}
  SDL2, SDL2_ttf,
  Classes, SysUtils, IniFiles,
  EkronGame, EkronMobileUI, EkronCombat, EkronDice, CardCatalog, PlatformAuth,
  unit_ui, unit_db, unit_screens, udp_server, udp_client, SDLIntroReader,
  SDLPK4Assets;

const
  WINDOW_TITLE  = 'Ekron Customizable Card Game';
  FONT_PATH     = '/System/Library/Fonts/Helvetica.ttc';  // macOS system font
  CONFIG_PATH   = 'config.ini';

type
  TAppPhase = (apIntro, apAuth, apGame);

  { Wrapper class so we can use a `procedure ... of object` callback
    from unit_screens.TApp.OnLoginSuccess. }
  TAppController = class
    procedure HandleLoginSuccess(const User: TUserInfo);
    procedure HandlePlatformAuth(const AResult: TPlatformAuthResult);
    procedure HandleIntroFinished;
  end;

var
  // Fixed 800x600 on desktop; on mobile these are overwritten in
  // InitializeSDL with the device's actual full-screen pixel resolution
  // once the window/renderer exist, so every UI class below is laid out
  // against real screen dimensions instead of a letterboxed fixed canvas.
  WINDOW_WIDTH:  Integer = 800;
  WINDOW_HEIGHT: Integer = 600;

  // SDL reports touch/mouse coordinates in the window's point space, but
  // WINDOW_WIDTH/HEIGHT above (and everything drawn against them) are in
  // real pixels once ALLOW_HIGHDPI is honored - on a 2x/3x mobile display
  // those are different numbers. Every incoming event coordinate gets
  // multiplied by these before reaching any handler; 1.0 on desktop, where
  // the window is created at its point size directly so there's nothing
  // to convert.
  EventScaleX: Double = 1.0;
  EventScaleY: Double = 1.0;

  window:      PSDL_Window;
  renderer:    PSDL_Renderer;
  mobileUI:    TEkronMobileUI;
  authApp:     TApp;
  introReader: TIntroReader;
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
{$IF DEFINED(IOS) OR DEFINED(IPHONESIM) OR DEFINED(ANDROID)}
var
  pointW, pointH: cint;
{$ENDIF}
begin
  // Real touches generate SDL_FINGERDOWN/UP/MOTION, which HandleEvents
  // handles directly (see below) with proper pixel-space coordinates.
  // Without this hint SDL may *also* synthesize a mouse event from the
  // same touch, double-handling every tap - one real coordinate system,
  // not two racing against each other.
  SDL_SetHint(SDL_HINT_TOUCH_MOUSE_EVENTS, '0');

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
      {$IF DEFINED(IOS) OR DEFINED(IPHONESIM) OR DEFINED(ANDROID)}
      or SDL_WINDOW_FULLSCREEN_DESKTOP
      {$ENDIF}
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

  {$IF DEFINED(IOS) OR DEFINED(IPHONESIM) OR DEFINED(ANDROID)}
  // SDL_WINDOW_FULLSCREEN_DESKTOP ignores the requested w/h above and
  // always fills the device's native resolution, but the resize to that
  // resolution happens via the UIKit/Cocoa runloop rather than
  // synchronously inside SDL_CreateWindow - querying immediately can catch
  // a stale intermediate size. Pumping events for a moment first lets that
  // resize settle before we read back the real pixel size (ALLOW_HIGHDPI
  // is set) that every UI class below gets laid out against.
  SDL_PumpEvents();
  SDL_Delay(50);
  SDL_PumpEvents();
  SDL_GetRendererOutputSize(renderer, @WINDOW_WIDTH, @WINDOW_HEIGHT);
  WriteLn('Mobile full-screen resolution: ', WINDOW_WIDTH, 'x', WINDOW_HEIGHT);

  // Touch/mouse events still arrive in the window's point space
  // (SDL_GetWindowSize), not the pixel space we just switched everything
  // to render/hit-test against - without this conversion every tap lands
  // at the wrong coordinates and controls become unclickable.
  SDL_GetWindowSize(window, @pointW, @pointH);
  if pointW > 0 then EventScaleX := WINDOW_WIDTH / pointW;
  if pointH > 0 then EventScaleY := WINDOW_HEIGHT / pointH;
  WriteLn('Event scale: ', EventScaleX:0:2, ' x ', EventScaleY:0:2,
          ' (point size ', pointW, 'x', pointH, ')');
  {$ENDIF}

  // If assets.pk4 is bundled with the app, prefer the packaged
  // DejaVuSans.ttf over FONT_PATH - the hardcoded macOS system font path
  // only happens to work here because the iOS Simulator runs as an
  // ordinary macOS process with a real filesystem; a real device or
  // Android has no such path at all.
  InitGamePK4;
  font      := PK4LoadFont('fonts/DejaVuSans.ttf', FONT_PATH, 18);
  smallFont := PK4LoadFont('fonts/DejaVuSans.ttf', FONT_PATH, 14);
  bigFont   := PK4LoadFont('fonts/DejaVuSans.ttf', FONT_PATH, 28);
  if (font = nil) or (smallFont = nil) or (bigFont = nil) then
  begin
    WriteLn('Font load failed (pk4 fonts/DejaVuSans.ttf, fallback ', FONT_PATH, '): ', TTF_GetError());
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
  // db stays nil on failure instead of Halt(1)ing - lets the SDL window and
  // auth UI still come up (useful for visually verifying a build with no
  // real MySQL server reachable, e.g. the iOS Simulator's sandbox has no
  // MySQL client library at all). TApp.DoLogin/DoRegister and
  // TAppController.HandlePlatformAuth check for this and show a message
  // instead of calling into a nil db.
  try
    db := TGameDB.Create(CONFIG_PATH);
    WriteLn('Connected to MySQL.');
  except
    on E: Exception do
      WriteLn('Cannot connect to MySQL (running without login): ', E.Message);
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

  // Try Game Center / Play Games first; falls through to the manual
  // login/register screen above on failure (desktop always does).
  RequestPlatformAuthentication(@controller.HandlePlatformAuth);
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

procedure TAppController.HandleIntroFinished;
begin
  EnterAuthPhase;
end;

procedure TAppController.HandlePlatformAuth(const AResult: TPlatformAuthResult);
var
  User: TUserInfo;
  ErrMsg: string;
begin
  if not AResult.Success then
  begin
    WriteLn('Platform auth unavailable: ', AResult.ErrorMessage);
    Exit; // stay on the manual login/register screen
  end;

  if db = nil then
  begin
    WriteLn('Platform auth succeeded but no database connection (running offline).');
    Exit;
  end;

  if db.LoginOrRegisterByPlatformId(AResult.Provider, AResult.PlatformPlayerId,
       AResult.DisplayName, User, ErrMsg) = arOk then
  begin
    currentUser := User;
    EnterGamePhase;
  end
  else
    WriteLn('Platform login failed: ', ErrMsg);
end;

procedure Cleanup;
begin
  if Assigned(mobileUI)    then mobileUI.Free;
  if Assigned(authApp)     then authApp.Free;
  if Assigned(introReader) then introReader.Free;
  if Assigned(controller)  then controller.Free;
  if Assigned(db)          then db.Free;

  if font      <> nil then TTF_CloseFont(font);
  if smallFont <> nil then TTF_CloseFont(smallFont);
  if bigFont   <> nil then TTF_CloseFont(bigFont);
  CloseGamePK4; // after the fonts that read from its pinned buffers are closed

  if renderer <> nil then SDL_DestroyRenderer(renderer);
  if window   <> nil then SDL_DestroyWindow(window);

  TTF_Quit();
  SDL_Quit();
end;

procedure HandleEvents;
var
  ex, ey: Integer;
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
          else if phase = apGame then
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
          ex := Round(event.button.x * EventScaleX);
          ey := Round(event.button.y * EventScaleY);
          case phase of
            apIntro: introReader.HandleMouseDown(ex, ey);
            apAuth:  authApp.HandleMouseDown(ex, ey);
            apGame:  mobileUI.HandleTouchDown(ex, ey);
          end;
        end;

      SDL_MOUSEBUTTONUP:
        if event.button.button = SDL_BUTTON_LEFT then
        begin
          ex := Round(event.button.x * EventScaleX);
          ey := Round(event.button.y * EventScaleY);
          case phase of
            apIntro: introReader.HandleMouseUp(ex, ey);
            apAuth:  authApp.HandleMouseUp(ex, ey);
            apGame:  mobileUI.HandleTouchUp(ex, ey);
          end;
        end;

      SDL_MOUSEMOTION:
        begin
          ex := Round(event.motion.x * EventScaleX);
          ey := Round(event.motion.y * EventScaleY);
          case phase of
            apIntro: introReader.HandleMouseMotion(ex, ey);
            apAuth:  authApp.HandleMouseMotion(ex, ey);
            apGame:
              if (event.motion.state and SDL_BUTTON_LMASK) <> 0 then
                mobileUI.HandleTouchMove(ex, ey);
          end;
        end;

      // Real touches (iOS/Android) arrive here, not as SDL_MOUSEBUTTON* -
      // touch->mouse synthesis is disabled above so these two paths don't
      // race and double-handle the same tap. tfinger.x/y are normalized
      // 0..1, so scale by the real pixel dimensions everything else
      // above is already laid out against - no EventScaleX/Y involved,
      // that conversion is specific to point-space mouse coordinates.
      SDL_FINGERDOWN:
        begin
          ex := Round(event.tfinger.x * WINDOW_WIDTH);
          ey := Round(event.tfinger.y * WINDOW_HEIGHT);
          case phase of
            apIntro: introReader.HandleMouseDown(ex, ey);
            apAuth:  authApp.HandleMouseDown(ex, ey);
            apGame:  mobileUI.HandleTouchDown(ex, ey);
          end;
        end;

      SDL_FINGERUP:
        begin
          ex := Round(event.tfinger.x * WINDOW_WIDTH);
          ey := Round(event.tfinger.y * WINDOW_HEIGHT);
          case phase of
            apIntro: introReader.HandleMouseUp(ex, ey);
            apAuth:  authApp.HandleMouseUp(ex, ey);
            apGame:  mobileUI.HandleTouchUp(ex, ey);
          end;
        end;

      SDL_FINGERMOTION:
        begin
          ex := Round(event.tfinger.x * WINDOW_WIDTH);
          ey := Round(event.tfinger.y * WINDOW_HEIGHT);
          case phase of
            apIntro: introReader.HandleMouseMotion(ex, ey);
            apAuth:  authApp.HandleMouseMotion(ex, ey);
            apGame:  mobileUI.HandleTouchMove(ex, ey);
          end;
        end;
    end;
  end;
end;

procedure Update(deltaTime: Double);
begin
  Catalog.Update;         // drain background download-thread callbacks
  UpdatePlatformAuth;     // drain Game Center / Play Games auth callbacks
  if phase = apGame then
    mobileUI.Update(deltaTime);
end;

procedure Render;
begin
  case phase of
    apIntro: introReader.Render;
    apAuth:  authApp.Render;
    apGame:  mobileUI.Render;
  end;
end;

procedure RunGame;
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

    // King Ekron introduction reads first; sign-in (and then the game
    // itself) only starts once the player clicks through to the end.
    introReader := TIntroReader.Create(renderer, font, bigFont,
                                       WINDOW_WIDTH, WINDOW_HEIGHT);
    introReader.OnFinished := @controller.HandleIntroFinished;
    phase := apIntro;
    SDL_SetWindowTitle(window, PChar(WINDOW_TITLE + ' - Introduction'));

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
end;

{$IF DEFINED(ANDROID) OR DEFINED(IOS) OR DEFINED(IPHONESIM)}

{$IF DEFINED(IOS) OR DEFINED(IPHONESIM)}
// UIApplicationMain bootstrap, baked into libSDL2.a - see the file header
// comment for why this is called directly instead of from a C main().
function SDL_UIKitRunApp(argc: cint; argv: PPAnsiChar; mainFunction: Pointer): cint; cdecl; external;
{$ENDIF}

function SDL_main(argc: cint; argv: PPAnsiChar): cint; cdecl;
begin
  RunGame;
  Result := 0;
end;

{$IFDEF ANDROID}
exports
  SDL_main,
  Java_com_pedro_cardgame_MainActivity_nativeOnPlayGamesSignInResult;
{$ENDIF}

begin
  {$IF DEFINED(IOS) OR DEFINED(IPHONESIM)}
  SDL_UIKitRunApp(0, nil, @SDL_main);
  {$ENDIF}
end.
{$ELSE}
begin
  RunGame;
end.
{$ENDIF}
