program ccg_sdl_standalone;

{$mode objfpc}{$H+}
{$DEFINE USE_SDL2}

// Standalone SDL2 build: skips the MySQL-backed login/auth phase
// (unit_db/unit_screens/sqldb/mysql80conn) entirely and goes straight
// into the game. Used for the aarch64-linux and aarch64-win64 targets,
// where no MySQL client library is available for cross-linking.

uses
  {$IFDEF UNIX}
  cthreads,
  {$ENDIF}
  SDL2, SDL2_ttf,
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
  while SDL_PollEvent(@event) <> 0 do
  begin
    case event.type_ of
      SDL_QUITEV:
        running := False;

      SDL_KEYDOWN:
        begin
          if event.key.keysym.sym = SDLK_ESCAPE then
            running := False
          else
            case event.key.keysym.sym of
              SDLK_n: mobileUI.InitializeGame;  // new game
            end;
        end;

      SDL_MOUSEBUTTONDOWN:
        if event.button.button = SDL_BUTTON_LEFT then
          mobileUI.HandleTouchDown(event.button.x, event.button.y);

      SDL_MOUSEBUTTONUP:
        if event.button.button = SDL_BUTTON_LEFT then
          mobileUI.HandleTouchUp(event.button.x, event.button.y);

      SDL_MOUSEMOTION:
        if (event.motion.state and SDL_BUTTON_LMASK) <> 0 then
          mobileUI.HandleTouchMove(event.motion.x, event.motion.y);
    end;
  end;
end;

begin
  WriteLn('Starting Ekron Card Game (standalone SDL2)...');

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
