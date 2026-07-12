unit vid_so;

{$mode objfpc}{$H+}

interface

{ Main windowed graphics interface module for Linux. Ported directly from
  sys/mac/vid_macos.pas - the logic is platform-agnostic (SDL2 + dynlibs),
  it just lived under sys/mac historically. The renderer plugin itself
  (e.g. ref_soft.so, loaded via VID_LoadRefresh below) owns the actual SDL
  window; this module only loads/unloads it and forwards cvars/commands. }

uses
  SysUtils,
  SDL2,
  ref,
  keys,
  Cvar,
  vid_h,
  Client,
  cl_scrn,
  Common,
  q_shared,
  Console,
  snd_dma,
  input,
  snd_sdl,
  sys_linux;

type
  vidmode_p = ^vidmode_t;
  vidmode_t = packed record
    description: PChar;
    width, height: Integer;
    mode: Integer;
  end;

procedure VID_CheckChanges;
procedure VID_Init;
procedure VID_Shutdown;
procedure VID_UpdateWindowPosAndSize(x, y: Integer); cdecl;
procedure VID_NewWindow(width, height: Integer); cdecl;
function VID_GetModeInfo(width, height: PInteger; mode: integer): qboolean; cdecl;

procedure VID_Printf(print_level: Integer; fmt: PChar; args: array of const);
procedure VID_Error(err_level: integer; fmt: PChar; args: array of const);

procedure AppActivate(fActive: Boolean; minimize: Boolean); cdecl;

const
  MAXPRINTMSG = 4096;

  vid_modes: array[0..10] of vidmode_t =
  (
    (description: 'Mode 0: 320x240'; width: 320; height: 240; mode: 0),
    (description: 'Mode 1: 400x300'; width: 400; height: 300; mode: 1),
    (description: 'Mode 2: 512x384'; width: 512; height: 384; mode: 2),
    (description: 'Mode 3: 640x480'; width: 640; height: 480; mode: 3),
    (description: 'Mode 4: 800x600'; width: 800; height: 600; mode: 4),
    (description: 'Mode 5: 960x720'; width: 960; height: 720; mode: 5),
    (description: 'Mode 6: 1024x768'; width: 1024; height: 768; mode: 6),
    (description: 'Mode 7: 1152x864'; width: 1152; height: 864; mode: 7),
    (description: 'Mode 8: 1280x960'; width: 1280; height: 960; mode: 8),
    (description: 'Mode 9: 1600x1200'; width: 1600; height: 1200; mode: 9),
    (description: 'Mode 10: 2048x1536'; width: 2048; height: 1536; mode: 10)
  );

var
  re: refexport_t;

  vid_gamma: cvar_p;
  vid_ref: cvar_p;
  vid_xpos: cvar_p;
  vid_ypos: cvar_p;
  vid_fullscreen: cvar_p;

  viddef: viddef_t;

const
  VID_NUM_MODES = (sizeof(vid_modes) div sizeof(vid_modes[0]));

implementation

uses
  dynlibs,
  cl_main,
  Cmd,
  Files,
  CPas;

var
  reflib_library: TLibHandle;
  reflib_active: qboolean = False;
  vidref_val: Integer;
  QuakeWindow: PSDL_Window = nil;

procedure VID_Printf_cdecl(print_level: Integer; fmt: PChar); cdecl;
begin
  VID_Printf(print_level, fmt, []);
end;

procedure VID_Error_cdecl(err_level: integer; fmt: PChar); cdecl;
begin
  VID_Error(err_level, fmt, []);
end;

procedure VID_MenuInit_cdecl; cdecl;
begin
end;

procedure VID_Printf(print_level: Integer; fmt: PChar; args: array of const);
var
  msg: array[0..MAXPRINTMSG - 1] of char;
begin
  DelphiStrFmt(msg, fmt, args);
  if (print_level = PRINT_ALL) then
    Com_Printf('%s', [msg])
  else if (print_level = PRINT_DEVELOPER) then
    Com_DPrintf('%s', [msg])
  else if (print_level = PRINT_ALERT) then
  begin
    Com_Printf('ALERT: %s'#10, [msg]);
  end;
end;

procedure VID_Error(err_level: integer; fmt: PChar; args: array of const);
var
  msg: array[0..MAXPRINTMSG - 1] of char;
begin
  DelphiStrFmt(msg, fmt, args);
  Com_Error(err_level, '%s', [msg]);
end;

procedure VID_Restart_f; cdecl;
begin
  vid_ref^.modified := True;
end;

procedure VID_Front_f; cdecl;
begin
  if Assigned(QuakeWindow) then
  begin
    SDL_RaiseWindow(QuakeWindow);
  end;
end;

function VID_GetModeInfo(width, height: PInteger; mode: integer): qboolean; cdecl;
begin
  if (mode < 0) or (mode >= VID_NUM_MODES) then
  begin
    Result := False;
    Exit;
  end;

  width^ := vid_modes[mode].width;
  height^ := vid_modes[mode].height;

  Result := True;
end;

// No sound backend implements S_Activate on this platform; no-op.
procedure S_Activate(fActive: Boolean);
begin
end;

procedure AppActivate(fActive, minimize: Boolean); cdecl;
begin
  Minimized := minimize;
  Key_ClearStates;

  ActiveApp := Ord( fActive and (not Minimized) );

  if ActiveApp = 0 then
  begin
    SDL_SetRelativeMouseMode(SDL_FALSE);
    IN_Activate(False);
    S_Activate(False);
  end
  else
  begin
    SDL_SetRelativeMouseMode(SDL_TRUE);
    IN_Activate(True);
    S_Activate(True);
  end;
end;

procedure VID_UpdateWindowPosAndSize(x, y: Integer); cdecl;
begin
  if Assigned(QuakeWindow) then
  begin
    SDL_SetWindowPosition(QuakeWindow, x, y);
  end
  else
  begin
    Com_Printf('VID_UpdateWindowPosAndSize called before SDL window is created.'#10, []);
  end;
end;

procedure VID_NewWindow(width, height: Integer); cdecl;
begin
  viddef.width := width;
  viddef.height := height;

  if Assigned(QuakeWindow) then
  begin
    SDL_SetWindowSize(QuakeWindow, width, height);
    if vid_fullscreen^.value <> 0 then
    begin
      SDL_SetWindowFullscreen(QuakeWindow, SDL_WINDOW_FULLSCREEN_DESKTOP);
    end
    else
    begin
      SDL_SetWindowFullscreen(QuakeWindow, 0);
    end;
  end;

  cl.force_refdef := True;
end;

procedure VID_FreeReflib;
begin
  if (reflib_library <> 0) then
  begin
    dynlibs.UnloadLibrary(reflib_library);
  end;

  FillChar(re, SizeOf(re), 0);
  reflib_library := 0;
  reflib_active := False;
end;

// ---- Built-in null/stub renderer ----
// Allows VID_Init to succeed on Linux when no renderer .so is present.
function  NullR_Init(hinstance: cardinal; wndproc: pointer): Integer; cdecl; begin Result := 0; end;
procedure NullR_Shutdown; cdecl; begin end;
procedure NullR_BeginRegistration(map: PChar); cdecl; begin end;
function  NullR_RegisterModel(name: PChar): Pointer; cdecl; begin Result := nil; end;
function  NullR_RegisterSkin(name: PChar): Pointer; cdecl; begin Result := nil; end;
function  NullR_RegisterPic(name: PChar): Pointer; cdecl; begin Result := nil; end;
procedure NullR_SetSky(name: PChar; rotate: single; axis: vec3_p); cdecl; begin end;
procedure NullR_EndRegistration; cdecl; begin end;
procedure NullR_RenderFrame(fd: refdef_p); cdecl; begin end;
procedure NullR_DrawGetPicSize(w, h: PInteger; name: PChar); cdecl; begin if w <> nil then w^ := 0; if h <> nil then h^ := 0; end;
procedure NullR_DrawPic(x, y: Integer; name: PChar); cdecl; begin end;
procedure NullR_DrawStretchPic(x, y, w, h: Integer; name: PChar); cdecl; begin end;
procedure NullR_DrawChar(x, y, c: Integer); cdecl; begin end;
procedure NullR_DrawTileClear(x, y, w, h: Integer; name: PChar); cdecl; begin end;
procedure NullR_DrawFill(x, y, w, h, c: Integer); cdecl; begin end;
procedure NullR_DrawFadeScreen; cdecl; begin end;
procedure NullR_DrawStretchRaw(x, y, w, h, cols, rows: Integer; data: PByte); cdecl; begin end;
procedure NullR_CinematicSetPalette(palette: PByte); cdecl; begin end;
procedure NullR_BeginFrame(camera_separation: Single); cdecl; begin end;
procedure NullR_EndFrame; cdecl; begin end;
procedure NullR_AppActivate(activate: qboolean); cdecl; begin end;

procedure VID_UseNullRenderer;
begin
  FillChar(re, SizeOf(re), 0);
  re.api_version     := 3;
  re.Init            := @NullR_Init;
  re.Shutdown        := @NullR_Shutdown;
  re.BeginRegistration := @NullR_BeginRegistration;
  re.RegisterModel   := @NullR_RegisterModel;
  re.RegisterSkin    := @NullR_RegisterSkin;
  re.RegisterPic     := @NullR_RegisterPic;
  re.SetSky          := @NullR_SetSky;
  re.EndRegistration := @NullR_EndRegistration;
  re.RenderFrame     := @NullR_RenderFrame;
  re.DrawGetPicSize  := @NullR_DrawGetPicSize;
  re.DrawPic         := @NullR_DrawPic;
  re.DrawStretchPic  := @NullR_DrawStretchPic;
  re.DrawChar        := @NullR_DrawChar;
  re.DrawTileClear   := @NullR_DrawTileClear;
  re.DrawFill        := @NullR_DrawFill;
  re.DrawFadeScreen  := @NullR_DrawFadeScreen;
  re.DrawStretchRaw  := @NullR_DrawStretchRaw;
  re.CinematicSetPalette := @NullR_CinematicSetPalette;
  re.BeginFrame      := @NullR_BeginFrame;
  re.EndFrame        := @NullR_EndFrame;
  re.AppActivate     := @NullR_AppActivate;
  reflib_active := True;
  WriteLn('[VID] using built-in null renderer');
end;

function VID_LoadRefresh(name: PChar): qboolean; cdecl;
type
  TGetRefAPI = function(imp: refimport_t): refexport_t; cdecl;
  TConPrintfProc = procedure(print_level: Integer; str: PChar); cdecl; varargs;
  TSysErrorProc = procedure(err_level: Integer; str: PChar); cdecl; varargs;
var
  ri: refimport_t;
  GetRefAPI_Proc: TGetRefAPI;
begin
  if (reflib_active) then
  begin
    re.Shutdown;
    VID_FreeReflib;
  end;

  Com_Printf('------- Loading %s -------'#10, [name]);

  reflib_library := dynlibs.LoadLibrary(name);
  if (reflib_library = 0) then
  begin
    Com_Printf('LoadLibrary("%s") failed: %s'#10, [name, PChar(SysUtils.SysErrorMessage(SysUtils.GetLastOSError))]);
    Result := False;
    Exit;
  end;

  ri.Cmd_AddCommand := @Cmd_AddCommand;
  ri.Cmd_RemoveCommand := @Cmd_RemoveCommand;
  ri.Cmd_Argc := @Cmd_Argc;
  ri.Cmd_Argv := @Cmd_Argv;
  ri.Cmd_ExecuteText := @Cbuf_ExecuteText;
  ri.Con_Printf := TConPrintfProc(Pointer(@VID_Printf_cdecl));
  ri.Sys_Error := TSysErrorProc(Pointer(@VID_Error_cdecl));
  ri.FS_LoadFile := @FS_LoadFile;
  ri.FS_FreeFile := @FS_FreeFile;
  ri.FS_Gamedir := @FS_Gamedir;
  ri.Cvar_Get := @Cvar_Get;
  ri.Cvar_Set := @Cvar_Set;
  ri.Cvar_SetValue := @Cvar_SetValue;
  ri.Vid_GetModeInfo := @VID_GetModeInfo;
  ri.Vid_MenuInit := @VID_MenuInit_cdecl;
  ri.Vid_NewWindow := @VID_NewWindow;

  GetRefAPI_Proc := TGetRefAPI(dynlibs.GetProcedureAddress(reflib_library, 'GetRefAPI'));
  if not Assigned(GetRefAPI_Proc) then
  begin
    Com_Error(ERR_FATAL, 'GetProcedureAddress failed for "GetRefAPI" in %s: %s', [name, SysUtils.SysErrorMessage(SysUtils.GetLastOSError)]);
    VID_FreeReflib;
    Result := False;
    Exit;
  end;

  re := GetRefAPI_Proc(ri);

  if (re.Init(LongWord(PtrUInt(QuakeWindow)), nil) = -1) then
  begin
    re.Shutdown;
    VID_FreeReflib;
    Result := False;
    Exit;
  end;

  Com_Printf('------------------------------------'#10, []);
  reflib_active := True;

  if Assigned(vid_ref) then
  begin
    if (StrComp(vid_ref^.string_, 'gl') = 0) then
      vidref_val := VIDREF_GL
    else if (StrComp(vid_ref^.string_, 'soft') = 0) then
      vidref_val := VIDREF_SOFT
    else
      vidref_val := VIDREF_OTHER;
  end else begin
    vidref_val := VIDREF_OTHER;
  end;

  Result := True;
end;

procedure VID_CheckChanges;
var
  name: array[0..100 - 1] of Char;
begin
  if (vid_ref^.modified) then
  begin
    cl.force_refdef := True;
    S_StopAllSounds;
  end;

  while (vid_ref^.modified) do
  begin
    vid_ref^.modified := False;
    vid_fullscreen^.modified := True;
    cl.refresh_prepped := False;
    cls.disable_screen := Integer(True);

    Com_sprintf(name, SizeOf(name), 'ref_%s.so', [vid_ref^.string_]);

    if (not VID_LoadRefresh(name)) then
    begin
      VID_UseNullRenderer;
      vid_ref^.modified := False;
    end;

    cls.disable_screen := Integer(False);
  end;

  if (vid_xpos^.modified or vid_ypos^.modified or vid_fullscreen^.modified) then
  begin
    if Assigned(QuakeWindow) then
    begin
      if (vid_fullscreen^.value = 0) then
      begin
        VID_UpdateWindowPosAndSize(Round(vid_xpos^.value), Round(vid_ypos^.value));
      end;

      if (vid_fullscreen^.modified) then
      begin
        if (vid_fullscreen^.value <> 0) then
          SDL_SetWindowFullscreen(QuakeWindow, SDL_WINDOW_FULLSCREEN_DESKTOP)
        else
          SDL_SetWindowFullscreen(QuakeWindow, 0);
        vid_fullscreen^.modified := False;
      end;
    end;

    vid_xpos^.modified := False;
    vid_ypos^.modified := False;
  end;
end;

procedure VID_Init;
begin
  vid_ref := Cvar_Get('vid_ref', 'soft', CVAR_ARCHIVE);
  vid_xpos := Cvar_Get('vid_xpos', '3', CVAR_ARCHIVE);
  vid_ypos := Cvar_Get('vid_ypos', '22', CVAR_ARCHIVE);
  vid_fullscreen := Cvar_Get('vid_fullscreen', '0', CVAR_ARCHIVE);
  vid_gamma := Cvar_Get('vid_gamma', '1', CVAR_ARCHIVE);

  Cmd_AddCommand('vid_restart', @VID_Restart_f);
  Cmd_AddCommand('vid_front', @VID_Front_f);

  VID_CheckChanges;
end;

procedure VID_Shutdown;
begin
  if (reflib_active) then
  begin
    re.Shutdown;
    VID_FreeReflib;
  end;
end;

end.
