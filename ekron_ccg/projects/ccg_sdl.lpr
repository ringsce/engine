program ccg_sdl;

{$mode objfpc}{$H+}
{$IFDEF DARWIN}
  {$LINKEROPTIONS -Xlinker -macos_version_min -Xlinker 11.0}
{$ENDIF}
{$DEFINE USE_SDL2}


uses
  {$IFDEF UNIX}
  cthreads,
  {$ENDIF}
  SDL2, SDL2_ttf,
  Classes, SysUtils,
  EkronGame, EkronMobileUI, EkronCombat, EkronDice;

const
  WINDOW_WIDTH = 800;
  WINDOW_HEIGHT = 600;
  WINDOW_TITLE = 'Ekron Customizable Card Game';
  FONT_PATH = '/System/Library/Fonts/Helvetica.ttc'; // macOS system font

var
  window: PSDL_Window;
  renderer: PSDL_Renderer;
  mobileUI: TEkronMobileUI;
  running: Boolean;
  event: TSDL_Event;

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

  renderer := SDL_CreateRenderer(window, -1, SDL_RENDERER_ACCELERATED or SDL_RENDERER_PRESENTVSYNC);
  if renderer = nil then
  begin
    WriteLn('Renderer creation failed: ', SDL_GetError());
    SDL_DestroyWindow(window);
    SDL_Quit();
    Halt(1);
  end;

  WriteLn('SDL initialized successfully');
end;

procedure Cleanup;
begin
  if Assigned(mobileUI) then
    mobileUI.Free;

  if renderer <> nil then
    SDL_DestroyRenderer(renderer);

  if window <> nil then
    SDL_DestroyWindow(window);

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

      SDL_MOUSEBUTTONDOWN:
        if event.button.button = SDL_BUTTON_LEFT then
          mobileUI.HandleTouchDown(event.button.x, event.button.y);

      SDL_MOUSEBUTTONUP:
        if event.button.button = SDL_BUTTON_LEFT then
          mobileUI.HandleTouchUp(event.button.x, event.button.y);

      SDL_MOUSEMOTION:
        if (event.motion.state and SDL_BUTTON_LMASK) <> 0 then
          mobileUI.HandleTouchMove(event.motion.x, event.motion.y);

      SDL_KEYDOWN:
        case event.key.keysym.sym of
          SDLK_ESCAPE: running := False;
          SDLK_n: mobileUI.InitializeGame; // New game
        end;
    end;
  end;
end;

procedure Update(deltaTime: Double);
begin
  mobileUI.Update(deltaTime);
end;

procedure Render;
begin
  mobileUI.Render;
end;

var
  lastTime, currentTime: UInt32;
  deltaTime: Double;

begin
  WriteLn('Starting Ekron Card Game with SDL2...');

  InitializeSDL;

  try
    // Initialize mobile UI
    mobileUI := TEkronMobileUI.Create(renderer, WINDOW_WIDTH, WINDOW_HEIGHT, FONT_PATH);

    // Initialize game with sample cards
    mobileUI.InitializeGame;

    running := True;
    lastTime := SDL_GetTicks();

    // Main game loop
    while running do
    begin
      currentTime := SDL_GetTicks();
      deltaTime := (currentTime - lastTime) / 1000.0;
      lastTime := currentTime;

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
