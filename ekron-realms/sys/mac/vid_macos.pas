unit vid_macos;

{$mode objfpc}{$H+} // objfpc mode for classes, {$H+} for strings as AnsiString by default

interface

{ Main windowed and fullscreen graphics interface module. This module
  is used for both the software and OpenGL rendering versions of the
  Quake refresh engine. }

uses
  SysUtils, // Needed for LoadPackage, GetProcAddress
  SDL2,     // Crucial: Add SDL2 for cross-platform system functionality
  // Own Quake Units
  ref,      // This unit is crucial for 're' (renderer export)
  keys,
  Cvar,
  vid_h,
  Client,   // Provides ActiveApp (ensure ActiveApp is in Client.pas interface var section)
  cl_scrn,
  Common,
  q_shared,
  Console,
  snd_dma,
  input,

  // Platform-specific sound and system units, conditionally included
  {$IFDEF LINUX}
  snd_sdl in '../linux/snd_sdl.pas',
  sys_linux in '../linux/sys_linux.pas',
  {$ENDIF}

  {$IFDEF DARWIN}
  snd_mac in '../mac/snd_mac.pas',
  sys_mac in '../mac/sys_mac.pas'
  {$ENDIF}
  ; // This semicolon terminates the entire uses clause

type
  vidmode_p = ^vidmode_t;
  vidmode_t = packed record
    description: PChar;
    width, height: Integer;
    mode: Integer;
  end;

// Forward declarations for procedures/functions used in the interface section
procedure VID_CheckChanges;
procedure VID_Init;
procedure VID_Shutdown;
procedure VID_UpdateWindowPosAndSize(x, y: Integer); cdecl; // Added cdecl back, it's a callback
procedure VID_NewWindow(width, height: Integer); cdecl;      // Added cdecl back, it's a callback
function VID_GetModeInfo(width, height: PInteger; mode: integer): qboolean; cdecl; // Added cdecl back, it's a callback

// These are still needed if the refresh DLL calls them back (e.g., for logging/errors)
procedure VID_Printf(print_level: Integer; fmt: PChar; args: array of const);
procedure VID_Error(err_level: integer; fmt: PChar; args: array of const);


// Procedures for activating/deactivating the application focus, input, audio, etc.
procedure AppActivate(fActive: Boolean; minimize: Boolean); cdecl;

const
  MAXPRINTMSG = 4096;

  {──── 128‑entry PC/USB scan‑code → Quake key map ────}
  scantokey: array[0..127] of Byte = (
      // 00-0F
      0, 27,  Ord('1'), Ord('2'), Ord('3'), Ord('4'), Ord('5'), Ord('6'),
    Ord('7'), Ord('8'), Ord('9'), Ord('0'), Ord('-'), Ord('='), K_BACKSPACE, 9,
      // 10-1F
    Ord('q'), Ord('w'), Ord('e'), Ord('r'), Ord('t'), Ord('y'), Ord('u'), Ord('i'),
    Ord('o'), Ord('p'), Ord('['), Ord(']'), 13, K_CTRL,  Ord('a'), Ord('s'),
      // 20-2F
    Ord('d'), Ord('f'), Ord('g'), Ord('h'), Ord('j'), Ord('k'), Ord('l'), Ord(';'),
    Ord(''''),Ord('`'), K_SHIFT, Ord('\'), Ord('z'), Ord('x'), Ord('c'), Ord('v'),
      // 30-3F
    Ord('b'), Ord('n'), Ord('m'), Ord(','), Ord('.'), Ord('/'), K_SHIFT, Ord('*'),
    K_ALT,  Ord(' '), 0, K_F1, K_F2, K_F3, K_F4, K_F5,
      // 40-4F
    K_F6, K_F7, K_F8, K_F9, K_F10, K_PAUSE, 0, K_HOME,
    K_UPARROW, K_PGUP, K_KP_MINUS, K_LEFTARROW, K_KP_5, K_RIGHTARROW, K_KP_PLUS, K_END,
      // 50-5F
    K_DOWNARROW, K_PGDN, K_INS, K_DEL, 0, 0, 0, K_F11,
    K_F12, 0, 0, 0, 0, 0, 0, 0,
      // 60-6F
      0, 0, 0, 0, 0, 0, 0, 0,
      0, 0, 0, 0, 0, 0, 0, 0,
      // 70-7F
      0, 0, 0, 0, 0, 0, 0, 0,
      0, 0, 0, 0, 0, 0, 0, 0
  );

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
  // Structure containing functions exported from refresh DLL
  re: refexport_t; // 're' is declared here. Ensure refexport_t is visible from 'ref' unit.

  // Console variables that we need to access from this module
  vid_gamma: cvar_p;      // This is the correct declaration for the cvar pointer
  vid_ref: cvar_p;        // Name of Refresh DLL loaded
  vid_xpos: cvar_p;       // X coordinate of window position
  vid_ypos: cvar_p;       // Y coordinate of window position
  vid_fullscreen: cvar_p;

  // Global variables used internally by this module
  viddef: viddef_t;       // global video state; used by other modules

const
  VID_NUM_MODES = (sizeof(vid_modes) div sizeof(vid_modes[0]));

implementation

uses
  dynlibs,
  cl_main,
  Cmd,
  Files,
  CPas // For DelphiStrFmt
  ;

var
  // Static Variables (moved QuakeWindow here as it's typically managed internally by this unit)
  reflib_library: TLibHandle;
  reflib_active: qboolean = False;
  vidref_val: Integer; // Declared here once, as it's for internal use by this implementation
  QuakeWindow: PSDL_Window = nil; // Declared here once, for internal management
  InputInitialized: Boolean = False;


  // These are now C-compatible wrappers for the procedures above, used for function pointers
  // in refimport_t.
  // Removed cdecl from the procedure declaration itself. The 'cdecl' is on the function pointer type
  // (e.g., in refimport_t) that will point to this procedure.
  procedure VID_Printf_cdecl(print_level: Integer; fmt: PChar); cdecl;
  begin
    VID_Printf(print_level, fmt, []);
  end;

  procedure VID_Error_cdecl(err_level: integer; fmt: PChar); cdecl;
  begin
    VID_Error(err_level, fmt, []);
  end;

  // Stub for the refresh DLL's menu-init callback; no renderer plugin is
  // currently loaded, so this is never invoked.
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
    // For a real game, you might want a GUI alert here (e.g., SDL_ShowSimpleMessageBox)
    Com_Printf('ALERT: %s'#10, [msg]); // Fallback to console print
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
  // Access as pointer
  vid_ref^.modified := True;
end;

procedure VID_Front_f; cdecl;
begin
  if Assigned(QuakeWindow) then
  begin
    SDL_RaiseWindow(QuakeWindow); // Bring the window to front
  end;
end;

function MapKey(key: Integer): Integer;
// Assuming 'key' here is an SDL_Scancode (which is an Integer type in SDL2 bindings).
// The scantokey array currently only supports indices up to 127.
// SDL_Scancode values can be much higher (e.g., SDL_SCANCODE_GRAVE is 52, SDL_SCANCODE_KP_ENTER is 88).
// For a robust solution, you'd need a larger `scantokey` array or a different mapping strategy.
var
  scancode_index: Integer;

begin
  scancode_index := key; // Direct use of SDL_Scancode as index

  if (scancode_index < 0) or (scancode_index >= Length(scantokey)) then // Use Length for array size
  begin
    Result := 0; // Invalid scancode
    Exit;
  end;

  Result := scantokey[scancode_index];

  // Additional handling for specific keys if SDL's default mapping doesn't align
  // with Quake's K_KP_ constants for numpad/extended keys.
  // This part needs careful testing with actual SDL events.
  // Example: SDL_SCANCODE_KP_ENTER could map directly to K_KP_ENTER.
  case Result of
    K_HOME: Result := K_KP_HOME;
    K_UPARROW: Result := K_KP_UPARROW;
    K_PGUP: Result := K_KP_PGUP;
    K_LEFTARROW: Result := K_KP_LEFTARROW;
    K_RIGHTARROW: Result := K_KP_RIGHTARROW;
    K_END: Result := K_KP_END;
    K_DOWNARROW: Result := K_KP_DOWNARROW;
    K_PGDN: Result := K_KP_PGDN;
    K_INS: Result := K_KP_INS;
    K_DEL: Result := K_KP_DEL;
    // Add more specific SDL to Quake key mappings as needed.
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

  // An app is “active” only when not minimised.
  ActiveApp := Ord( fActive and (not Minimized) );

  if ActiveApp = 0 then
  begin
    // Release mouse grab and deactivate input/sound when inactive.
    SDL_SetRelativeMouseMode(SDL_FALSE);
    IN_Activate(False); // Assuming IN_Activate exists in an input unit.
    S_Activate(False);
  end
  else
  begin
    // Grab mouse and activate input/sound when active.
    SDL_SetRelativeMouseMode(SDL_TRUE);
    IN_Activate(True); // Assuming IN_Activate exists in an input unit.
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
    // Handle fullscreen toggle
    if vid_fullscreen^.value <> 0 then // If fullscreen is desired
    begin
      // SDL_WINDOW_FULLSCREEN_DESKTOP for borderless fullscreen, SDL_WINDOW_FULLSCREEN for true fullscreen.
      SDL_SetWindowFullscreen(QuakeWindow, SDL_WINDOW_FULLSCREEN_DESKTOP);
    end
    else
    begin
      SDL_SetWindowFullscreen(QuakeWindow, 0); // Windowed mode
    end;
  end;

  cl.force_refdef := True; // Can't use a paused refdef.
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
// Allows VID_Init to succeed on macOS when no renderer DLL is present.
// All drawing calls are no-ops; Init returns 0 (success).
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
  re.api_version     := 3; // standard Quake 2 API version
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
  // Define the type for the GetRefAPI function pointer, as expected by the refresh DLL
  TGetRefAPI = function(imp: refimport_t): refexport_t; cdecl;
  // refimport_t's Con_Printf/Sys_Error fields are cdecl varargs procedural
  // types; our wrappers are plain cdecl, so cast their addresses via these
  // matching types when populating ri.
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

  // Use dynlibs for cross-platform dynamic library loading
  reflib_library := dynlibs.LoadLibrary(name);
  if (reflib_library = 0) then
  begin
    Com_Printf('LoadLibrary("%s") failed: %s'#10, [name, PChar(SysUtils.SysErrorMessage(SysUtils.GetLastOSError))]);
    Result := False;
    Exit;
  end;

  // Populate the refimport_t structure with pointers to our functions
  ri.Cmd_AddCommand := @Cmd_AddCommand;
  ri.Cmd_RemoveCommand := @Cmd_RemoveCommand;
  ri.Cmd_Argc := @Cmd_Argc;
  ri.Cmd_Argv := @Cmd_Argv;
  ri.Cmd_ExecuteText := @Cbuf_ExecuteText;
  ri.Con_Printf := TConPrintfProc(Pointer(@VID_Printf_cdecl)); // Pass address of wrapper procedure
  ri.Sys_Error := TSysErrorProc(Pointer(@VID_Error_cdecl));    // Pass address of wrapper procedure
  ri.FS_LoadFile := @FS_LoadFile;
  ri.FS_FreeFile := @FS_FreeFile;
  ri.FS_Gamedir := @FS_Gamedir;
  ri.Cvar_Get := @Cvar_Get;
  ri.Cvar_Set := @Cvar_Set;
  ri.Cvar_SetValue := @Cvar_SetValue;
  ri.Vid_GetModeInfo := @VID_GetModeInfo;
  ri.Vid_MenuInit := @VID_MenuInit_cdecl;
  ri.Vid_NewWindow := @VID_NewWindow;

  // Use dynlibs for cross-platform procedure address retrieval
  GetRefAPI_Proc := TGetRefAPI(dynlibs.GetProcedureAddress(reflib_library, 'GetRefAPI'));
  if not Assigned(GetRefAPI_Proc) then
  begin
    Com_Error(ERR_FATAL, 'GetProcedureAddress failed for "GetRefAPI" in %s: %s', [name, SysUtils.SysErrorMessage(SysUtils.GetLastOSError)]);
    VID_FreeReflib; // Ensure library is freed on error
    Result := False;
    Exit;
  end;

  // Call the GetRefAPI function from the loaded DLL to get the exported functions
  re := GetRefAPI_Proc(ri);

  // Pass the SDL window and OpenGL context (or nil if managed by renderer) to the renderer's Init function.
  // QuakeWindow should be set by the main program (Quake2Main.lpr) before this.
  if (re.Init(LongWord(PtrUInt(QuakeWindow)), nil) = -1) then // nil for GL context if renderer handles it, or if it's a software renderer
  begin
    re.Shutdown;
    VID_FreeReflib;
    Result := False;
    Exit;
  end;

  Com_Printf('------------------------------------'#10, []);
  reflib_active := True;

  // Set vidref_val based on loaded renderer
  if Assigned(vid_ref) then
  begin
    if (StrComp(vid_ref^.string_, 'gl') = 0) then
      vidref_val := VIDREF_GL
    else if (StrComp(vid_ref^.string_, 'soft') = 0) then
      vidref_val := VIDREF_SOFT
    else
      vidref_val := VIDREF_OTHER;
  end else begin
    vidref_val := VIDREF_OTHER; // Default if vid_ref cvar isn't set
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
    // Refresh has changed
    vid_ref^.modified := False;
    vid_fullscreen^.modified := True; // Mark fullscreen for update after refresh load
    cl.refresh_prepped := False;
    cls.disable_screen := Integer(True);

    // Use 'dylib' for macOS and 'so' for Linux shared libraries
    {$IFDEF DARWIN}
    Com_sprintf(name, SizeOf(name), 'ref_%s.dylib', [vid_ref^.string_]);
    {$ELSE}
    Com_sprintf(name, SizeOf(name), 'ref_%s.so', [vid_ref^.string_]);
    {$ENDIF}

    if (not VID_LoadRefresh(name)) then
    begin
      // No external renderer DLL found; use the built-in null renderer so
      // the engine can continue to initialize (Vulkan will be wired later).
      VID_UseNullRenderer;
      // Prevent the modified flag from looping again
      vid_ref^.modified := False;
    end;

    cls.disable_screen := Integer(False);
  end;

  // Update window position and fullscreen state after refresh is loaded/checked
  if (vid_xpos^.modified or vid_ypos^.modified or vid_fullscreen^.modified) then
  begin
    if Assigned(QuakeWindow) then
    begin
      // Update window position if not in fullscreen
      if (vid_fullscreen^.value = 0) then
      begin
        VID_UpdateWindowPosAndSize(Round(vid_xpos^.value), Round(vid_ypos^.value));
      end;

      // Apply fullscreen mode if changed
      if (vid_fullscreen^.modified) then
      begin
        if (vid_fullscreen^.value <> 0) then
          SDL_SetWindowFullscreen(QuakeWindow, SDL_WINDOW_FULLSCREEN_DESKTOP)
        else
          SDL_SetWindowFullscreen(QuakeWindow, 0); // Windowed mode
        vid_fullscreen^.modified := False;
      end;
    end;

    vid_xpos^.modified := False;
    vid_ypos^.modified := False;
  end;
end;

procedure VID_Init;
begin
  // Create the video variables so we know how to start the graphics drivers
  vid_ref := Cvar_Get('vid_ref', 'soft', CVAR_ARCHIVE);
  vid_xpos := Cvar_Get('vid_xpos', '3', CVAR_ARCHIVE);
  vid_ypos := Cvar_Get('vid_ypos', '22', CVAR_ARCHIVE);
  vid_fullscreen := Cvar_Get('vid_fullscreen', '0', CVAR_ARCHIVE);
  vid_gamma := Cvar_Get('vid_gamma', '1', CVAR_ARCHIVE);

  // Add some console commands that we want to handle
  Cmd_AddCommand('vid_restart', @VID_Restart_f);
  Cmd_AddCommand('vid_front', @VID_Front_f);

  // Start the graphics mode and load refresh DLL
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
