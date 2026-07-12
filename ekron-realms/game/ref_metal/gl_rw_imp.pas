unit gl_rw_imp;

{ Presentation layer for ref_metal: the GLimp_* contract gl_rmain.pas calls
  into, same as ref_gl2's, but with the actual on-screen presentation routed
  through Metal (mtl_present.pas) instead of SDL_GL_SwapWindow.

  Two SDL windows are involved: a hidden one carries the GL2.1 context the
  unmodified gl_rsurf/gl_mesh/etc drawing code renders into, and a visible
  SDL_WINDOW_METAL one backs the CAMetalLayer swapchain. Each frame,
  GLimp_EndFrame reads the GL-rendered pixels back (glReadPixels, in
  Metal's native BGRA8 byte order so no channel swap is needed) and hands
  them to mtl_present to upload into the next drawable and present. }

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
  SDL2, GL, GLext, gl_rmain, qgl_h, mtl_present;

var
  glWin: PSDL_Window = nil;
  glctx: PSDL_GLContext = nil;
  presentWin: PSDL_Window = nil;
  metalOk: Boolean = false;
  readbackBuf: Pointer = nil;
  readbackW, readbackH: Integer;

function GLimp_Init(hinstance: Cardinal; hWnd: Pointer): qboolean; cdecl;
begin
  SDL_InitSubSystem(SDL_INIT_VIDEO);
  Result := True;
end;

procedure DestroySurface;
begin
  metalOk := false;
  MTL_Shutdown;
  if glctx <> nil then
  begin
    SDL_GL_DeleteContext(glctx);
    glctx := nil;
  end;
  if glWin <> nil then
  begin
    SDL_DestroyWindow(glWin);
    glWin := nil;
  end;
  if presentWin <> nil then
  begin
    SDL_DestroyWindow(presentWin);
    presentWin := nil;
  end;
  if readbackBuf <> nil then
  begin
    FreeMem(readbackBuf);
    readbackBuf := nil;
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

  SDL_GL_SetAttribute(SDL_GL_CONTEXT_MAJOR_VERSION, 2);
  SDL_GL_SetAttribute(SDL_GL_CONTEXT_MINOR_VERSION, 1);

  // offscreen GL window: the unmodified ref_gl2 drawing code renders here
  glWin := SDL_CreateWindow('Ekron Realms (GL offscreen)',
    SDL_WINDOWPOS_UNDEFINED, SDL_WINDOWPOS_UNDEFINED,
    pwidth, pheight, SDL_WINDOW_OPENGL or SDL_WINDOW_HIDDEN);
  if glWin = nil then
  begin
    Result := rserr_unknown;
    Exit;
  end;

  glctx := SDL_GL_CreateContext(glWin);
  if glctx = nil then
  begin
    DestroySurface;
    Result := rserr_unknown;
    Exit;
  end;

  SDL_GL_MakeCurrent(glWin, glctx);
  SDL_GL_SetSwapInterval(0); // presentation timing is driven by Metal now

  // visible Metal-backed window: actual on-screen presentation
  presentWin := SDL_CreateWindow('Ekron Realms',
    SDL_WINDOWPOS_UNDEFINED, SDL_WINDOWPOS_UNDEFINED,
    pwidth, pheight, SDL_WINDOW_METAL or SDL_WINDOW_SHOWN);
  if presentWin = nil then
  begin
    DestroySurface;
    Result := rserr_unknown;
    Exit;
  end;

  metalOk := MTL_Init(presentWin);
  if not metalOk then
  begin
    RI_Printf(PRINT_ALL, 'ref_metal: Metal swapchain init failed, frames will not be presented'#10, []);
  end;

  readbackW := pwidth;
  readbackH := pheight;
  GetMem(readbackBuf, readbackW * readbackH * 4);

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
  if (glWin = nil) or (readbackBuf = nil) then
    Exit;

  // GL_BGRA + GL_UNSIGNED_BYTE matches MTLPixelFormatBGRA8Unorm byte order
  // directly - no channel swap needed before handing this to Metal.
  glReadPixels(0, 0, readbackW, readbackH, GL_BGRA, GL_UNSIGNED_BYTE, readbackBuf);

  if metalOk then
    MTL_PresentBGRA(readbackBuf, readbackW, readbackH);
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
  // no-op: Metal drives presentation timing for ref_metal, not GL swap
end;

end.
