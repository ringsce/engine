unit gl_rw_imp;

{ Cross-platform presentation layer for the OpenGL renderer (game/ref_gl).

  Implements the classic Quake2 GLimp_* contract that gl_rmain.pas calls
  into: Init/Shutdown/SetMode/BeginFrame/EndFrame/AppActivate/EnableLogging/
  LogNewFrame, plus the rserr_t result type. Pure SDL2 (window + GL context),
  identical on every platform, so unlike rw_imp.pas (ref_soft's equivalent)
  this needs no per-platform copy. No GL profile is requested, which gives
  the legacy/compatibility context this fixed-function-pipeline renderer
  needs on macOS, Linux and Windows alike. }

{$mode delphi}

interface

uses
  q_shared, ref;

type
  rserr_p = ^rserr_t;
  rserr_t = (
    rserr_ok,
    rserr_invalid_fullscreen,
    rserr_invalid_mode,
    rserr_unknown
    );

function GLimp_Init(hinstance: Cardinal; hWnd: Pointer): qboolean; cdecl;
procedure GLimp_Shutdown; cdecl;
function GLimp_SetMode(var pwidth, pheight: Integer; mode: Integer; fullscreen: qboolean): rserr_t; cdecl;
procedure GLimp_BeginFrame(camera_separation: Single); cdecl;
procedure GLimp_EndFrame; cdecl;
procedure GLimp_AppActivate(active: qboolean); cdecl;
procedure GLimp_EnableLogging(enable: qboolean); cdecl;
procedure GLimp_LogNewFrame; cdecl;
procedure GL_SDL_SetSwapInterval(interval: Integer);

implementation

uses
  SDL2, gl_rmain, qgl_h;

var
  win: PSDL_Window = nil;
  glctx: PSDL_GLContext = nil;

function GLimp_Init(hinstance: Cardinal; hWnd: Pointer): qboolean; cdecl;
begin
  SDL_InitSubSystem(SDL_INIT_VIDEO);
  Result := True;
end;

procedure DestroySurface;
begin
  if glctx <> nil then
  begin
    SDL_GL_DeleteContext(glctx);
    glctx := nil;
  end;
  if win <> nil then
  begin
    SDL_DestroyWindow(win);
    win := nil;
  end;
end;

procedure GLimp_Shutdown; cdecl;
begin
  DestroySurface;
end;

function GLimp_SetMode(var pwidth, pheight: Integer; mode: Integer; fullscreen: qboolean): rserr_t; cdecl;
begin
  if not ri.Vid_GetModeInfo(@pwidth, @pheight, mode) then
  begin
    Result := rserr_invalid_mode;
    Exit;
  end;

  DestroySurface;

  // request GL2.1 explicitly - no profile mask, so this stays the
  // compatibility context the GLSL built-ins (gl_Vertex, gl_MultiTexCoord0/1,
  // ftransform()) used by gl_shader.pas need.
  SDL_GL_SetAttribute(SDL_GL_CONTEXT_MAJOR_VERSION, 2);
  SDL_GL_SetAttribute(SDL_GL_CONTEXT_MINOR_VERSION, 1);

  win := SDL_CreateWindow('Ekron Realms',
    SDL_WINDOWPOS_UNDEFINED, SDL_WINDOWPOS_UNDEFINED,
    pwidth, pheight, SDL_WINDOW_OPENGL or SDL_WINDOW_SHOWN);
  if win = nil then
  begin
    Result := rserr_unknown;
    Exit;
  end;

  glctx := SDL_GL_CreateContext(win);
  if glctx = nil then
  begin
    DestroySurface;
    Result := rserr_unknown;
    Exit;
  end;

  SDL_GL_MakeCurrent(win, glctx);
  SDL_GL_SetSwapInterval(1);

  if fullscreen then
    Result := rserr_invalid_fullscreen
  else
    Result := rserr_ok;
end;

procedure GLimp_BeginFrame(camera_separation: Single); cdecl;
begin
end;

procedure GLimp_EndFrame; cdecl;
begin
  if win <> nil then
    SDL_GL_SwapWindow(win);
end;

procedure GLimp_AppActivate(active: qboolean); cdecl;
begin
end;

procedure GLimp_EnableLogging(enable: qboolean); cdecl;
begin
end;

procedure GLimp_LogNewFrame; cdecl;
begin
end;

procedure GL_SDL_SetSwapInterval(interval: Integer);
begin
  SDL_GL_SetSwapInterval(interval);
end;

end.
