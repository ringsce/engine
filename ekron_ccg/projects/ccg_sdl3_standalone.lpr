program ccg_sdl3_standalone;

{$mode objfpc}{$H+}
{$DEFINE USE_SDL3}

// Standalone SDL3 build: skips the MySQL-backed login/auth phase
// (unit_db/unit_screens/sqldb/mysql80conn) entirely and goes straight
// into the game. Mirrors ccg_sdl_standalone.lpr but targets SDL3 via
// SDL3-for-Pascal, with EkronGame/EkronMobileUI's SDL2 calls adapted
// through the SDL3Compat shim unit.

uses
  {$IFDEF UNIX}
  cthreads,
  {$ENDIF}
  SDL3, SDL3_ttf, SDL3Compat,
  Classes, SysUtils,
  EkronGame, EkronMobileUI, EkronCombat, EkronDice;

const
  WINDOW_WIDTH  = 800;
  WINDOW_HEIGHT = 600;
  WINDOW_TITLE  = 'Ekron Customizable Card Game';
  FONT_RELPATH  = 'assets/fonts/DejaVuSans.ttf';

var
  window:      PSDL_Window;
  renderer:    PSDL_Renderer;
  mobileUI:    TEkronMobileUI;
  fontPath:    string;

  running:     Boolean;
  event:       TSDL_Event;

  lastTime, currentTime: UInt64;
  deltaTime: Double;

procedure InitializeSDL;
begin
  if not SDL_Init(SDL_INIT_VIDEO) then
  begin
    WriteLn('SDL initialization failed: ', SDL_GetError());
    Halt(1);
  end;

  if TTF_Init() < 0 then
  begin
    WriteLn('SDL_ttf initialization failed: ', SDL_GetError());
    Halt(1);
  end;

  window := SDL_CreateWindow(
    WINDOW_TITLE,
    WINDOW_WIDTH,
    WINDOW_HEIGHT,
    SDL_WINDOW_HIGH_PIXEL_DENSITY
  );

  if window = nil then
  begin
    WriteLn('Window creation failed: ', SDL_GetError());
    SDL_Quit();
    Halt(1);
  end;

  renderer := SDL_CreateRenderer(window, nil);
  if renderer = nil then
  begin
    WriteLn('Renderer creation failed: ', SDL_GetError());
    SDL_DestroyWindow(window);
    SDL_Quit();
    Halt(1);
  end;

  SDL_SetRenderVSync(renderer, 1);

  WriteLn('SDL initialized successfully');
end;

procedure Cleanup;
begin
  if Assigned(mobileUI) then mobileUI.Free;

  if renderer <> nil then SDL_DestroyRenderer(renderer);
  if window   <> nil then SDL_DestroyWindow(window);

  TTF_Quit();
  SDL_Quit();
end;

procedure HandleEvents;
begin
  while SDL_PollEvent(@event) do
  begin
    case event.type_ of
      SDL_EVENT_QUIT:
        running := False;

      SDL_EVENT_KEY_DOWN:
        begin
          if event.key.key = SDLK_ESCAPE then
            running := False
          else
            case event.key.key of
              SDLK_n: mobileUI.InitializeGame;  // new game
            end;
        end;

      SDL_EVENT_MOUSE_BUTTON_DOWN:
        if event.button.button = SDL_BUTTON_LEFT then
          mobileUI.HandleTouchDown(Round(event.button.x), Round(event.button.y));

      SDL_EVENT_MOUSE_BUTTON_UP:
        if event.button.button = SDL_BUTTON_LEFT then
          mobileUI.HandleTouchUp(Round(event.button.x), Round(event.button.y));

      SDL_EVENT_MOUSE_MOTION:
        if (event.motion.state and SDL_BUTTON_LMASK) <> 0 then
          mobileUI.HandleTouchMove(Round(event.motion.x), Round(event.motion.y));
    end;
  end;
end;

begin
  WriteLn('Starting Ekron Card Game (standalone SDL3)...');

  fontPath := ExtractFilePath(ParamStr(0)) + FONT_RELPATH;
  if not FileExists(fontPath) then
    fontPath := FONT_RELPATH;

  InitializeSDL;

  try
    mobileUI := TEkronMobileUI.Create(renderer, WINDOW_WIDTH, WINDOW_HEIGHT, fontPath);
    mobileUI.InitializeGame;

    running  := True;
    lastTime := SDL_GetTicks();

    while running do
    begin
      currentTime := SDL_GetTicks();
      deltaTime   := (currentTime - lastTime) / 1000.0;
      lastTime    := currentTime;

      HandleEvents;
      mobileUI.Update(deltaTime);
      mobileUI.Render;

      SDL_Delay(16);
    end;

  finally
    Cleanup;
  end;

  WriteLn('Game terminated normally');
end.
