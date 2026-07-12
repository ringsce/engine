unit gl_shader;

{ GLSL shader support - the feature that actually distinguishes this
  renderer from ref_gl (OpenGL 1.2 fixed-function). Vertex submission for
  world surfaces still goes through the existing glBegin/glEnd +
  gl_MultiTexCoord0/1 immediate-mode path in gl_rsurf.pas unchanged - GL2.1
  compatibility contexts still feed those calls into the built-in GLSL
  attributes (gl_Vertex, gl_MultiTexCoord0/1, gl_Color), so the fixed-
  function texture-environment combine in GL_RenderLightmappedPoly can be
  swapped for an explicit shader program without touching the BSP/lightmap
  logic around it. }

{$mode delphi}

interface

uses
  GL, GLext, q_shared;

var
  lm_shader_program: GLuint = 0;
  lm_shader_ok: qboolean = false;

procedure GL_InitShaders;
procedure GL_ShutdownShaders;

implementation

uses
  qgl_h, gl_rmain;

const
  LM_VERTEX_SRC: PAnsiChar =
    'void main() {' + #10 +
    '  gl_Position = ftransform();' + #10 +
    '  gl_TexCoord[0] = gl_MultiTexCoord0;' + #10 +
    '  gl_TexCoord[1] = gl_MultiTexCoord1;' + #10 +
    '  gl_FrontColor = gl_Color;' + #10 +
    '}';

  LM_FRAGMENT_SRC: PAnsiChar =
    'uniform sampler2D diffuseTex;' + #10 +
    'uniform sampler2D lightmapTex;' + #10 +
    'void main() {' + #10 +
    '  vec4 diff = texture2D(diffuseTex, gl_TexCoord[0].st);' + #10 +
    '  vec4 lm = texture2D(lightmapTex, gl_TexCoord[1].st);' + #10 +
    '  gl_FragColor = diff * lm * gl_Color;' + #10 +
    '}';

procedure ResolveShaderEntryPoints;
begin
  glCreateShader := qwglGetProcAddress('glCreateShader');
  glShaderSource := qwglGetProcAddress('glShaderSource');
  glCompileShader := qwglGetProcAddress('glCompileShader');
  glGetShaderiv := qwglGetProcAddress('glGetShaderiv');
  glGetShaderInfoLog := qwglGetProcAddress('glGetShaderInfoLog');
  glCreateProgram := qwglGetProcAddress('glCreateProgram');
  glAttachShader := qwglGetProcAddress('glAttachShader');
  glLinkProgram := qwglGetProcAddress('glLinkProgram');
  glGetProgramiv := qwglGetProcAddress('glGetProgramiv');
  glGetProgramInfoLog := qwglGetProcAddress('glGetProgramInfoLog');
  glUseProgram := qwglGetProcAddress('glUseProgram');
  glGetUniformLocation := qwglGetProcAddress('glGetUniformLocation');
  glUniform1i := qwglGetProcAddress('glUniform1i');
  glDeleteShader := qwglGetProcAddress('glDeleteShader');
  glDeleteProgram := qwglGetProcAddress('glDeleteProgram');
end;

function CompileShader(shaderType: GLenum; src: PAnsiChar): GLuint;
var
  status: GLint;
  log: array[0..511] of AnsiChar;
  logLen: GLsizei;
begin
  Result := glCreateShader(shaderType);
  glShaderSource(Result, 1, PGLchar(@src), nil);
  glCompileShader(Result);

  status := GL_FALSE;
  glGetShaderiv(Result, GL_COMPILE_STATUS, @status);
  if status = GL_FALSE then
  begin
    logLen := 0;
    glGetShaderInfoLog(Result, SizeOf(log), @logLen, @log[0]);
    RI_Printf(PRINT_ALL, 'GL2: shader compile failed: %s'#10, [PChar(@log[0])]);
    glDeleteShader(Result);
    Result := 0;
  end;
end;

procedure GL_InitShaders;
var
  vs, fs: GLuint;
  status: GLint;
  log: array[0..511] of AnsiChar;
  logLen: GLsizei;
begin
  lm_shader_ok := false;
  lm_shader_program := 0;

  ResolveShaderEntryPoints;
  if not (Assigned(glCreateShader) and Assigned(glCreateProgram) and Assigned(glUseProgram)) then
  begin
    RI_Printf(PRINT_ALL, 'GL2: shader entry points not available, using fixed-function lightmap combine'#10, []);
    Exit;
  end;

  vs := CompileShader(GL_VERTEX_SHADER, LM_VERTEX_SRC);
  fs := CompileShader(GL_FRAGMENT_SHADER, LM_FRAGMENT_SRC);
  if (vs = 0) or (fs = 0) then
    Exit;

  lm_shader_program := glCreateProgram();
  glAttachShader(lm_shader_program, vs);
  glAttachShader(lm_shader_program, fs);
  glLinkProgram(lm_shader_program);

  status := GL_FALSE;
  glGetProgramiv(lm_shader_program, GL_LINK_STATUS, @status);
  if status = GL_FALSE then
  begin
    logLen := 0;
    glGetProgramInfoLog(lm_shader_program, SizeOf(log), @logLen, @log[0]);
    RI_Printf(PRINT_ALL, 'GL2: shader link failed: %s'#10, [PChar(@log[0])]);
    glDeleteProgram(lm_shader_program);
    lm_shader_program := 0;
    Exit;
  end;

  glUseProgram(lm_shader_program);
  glUniform1i(glGetUniformLocation(lm_shader_program, 'diffuseTex'), 0);
  glUniform1i(glGetUniformLocation(lm_shader_program, 'lightmapTex'), 1);
  glUseProgram(0);

  lm_shader_ok := true;
  RI_Printf(PRINT_ALL, '...GL2 lightmap shader compiled and linked OK'#10, []);
end;

procedure GL_ShutdownShaders;
begin
  if Assigned(glDeleteProgram) and (lm_shader_program <> 0) then
    glDeleteProgram(lm_shader_program);
  lm_shader_program := 0;
  lm_shader_ok := false;
end;

end.
