unit qgl_h;

{$mode delphi}

interface

uses
  GL, GLext, q_shared;

const
  // GL_SGIS_multitexture predates ARB_multitexture and isn't carried by
  // FPC's GL/GLext units; no GPU built in the last ~20 years exposes it.
  GL_TEXTURE0_SGIS = $835E;
  GL_TEXTURE1_SGIS = $835F;

var
  // Always left unassigned (see above) - the SGIS fallback path in
  // gl_rmain.pas/gl_rsurf.pas degrades gracefully via its own Assigned() checks.
  qglMTexCoord2fSGIS: procedure(target: GLenum; s, t: GLfloat); cdecl;
  qglSelectTextureSGIS: procedure(target: GLenum); cdecl;

function QGL_Init(const dllname: PChar): qboolean;
procedure QGL_Shutdown;
function qwglGetProcAddress(proc: PChar): Pointer;

implementation

uses
  SysUtils, SDL2;

function QGL_Init(const dllname: PChar): qboolean;
begin
  try
    GL.LoadOpenGL(string(dllname));
    Result := True;
  except
    Result := False;
  end;
end;

procedure QGL_Shutdown;
begin
  GL.FreeOpenGL;
end;

function qwglGetProcAddress(proc: PChar): Pointer;
begin
  Result := SDL_GL_GetProcAddress(proc);
end;

end.
