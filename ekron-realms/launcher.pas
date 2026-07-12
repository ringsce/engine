unit launcher;

{$mode objfpc}{$H+}

interface

// Shows a tiny picker window letting the user choose a renderer (software /
// OpenGL 1 / OpenGL 2) before the rest of the engine boots. The choice is
// written into baseq2/config.cfg's "vid_ref" line, so the normal
// per-platform boot path (Windows' WinMain_Run, the Darwin inline loop, or
// Main() on Linux) picks it up completely unchanged - this unit never
// touches argv/command-line parsing.
//
// On macOS this is a native Qt6 window (libqt6launcher.dylib, built by
// build_qt6launcher_mac_aarch64.sh, loaded dynamically at runtime - see
// TryQt6Picker below). If that dylib is missing or fails to load (Qt6 not
// installed), and on every other platform, it falls back to a small SDL2
// picker with a hand-rolled bitmap font - Qt6 + its libqt6pas-style bridge
// aren't available for this project's Linux/Windows aarch64 cross-compile
// toolchains, only for the native macOS host.
//
// Skipped entirely (no window, immediate return) if the caller already
// passed an explicit renderer/server choice on the command line (so
// scripted/automated launches, e.g. "+set vid_ref gl", and dedicated
// servers aren't blocked waiting on a click), or if no display is
// available (headless/CI environments) - in all cases the engine just
// boots with whatever vid_ref is already on disk.
procedure Launcher_Run;

implementation

uses
  SysUtils, Classes, SDL2
  {$IFDEF DARWIN}, dynlibs, nativebridge{$ENDIF};

{ ---------------------------------------------------------------------
  Tiny hand-rolled 5x7 bitmap font - just the glyphs the picker actually
  needs (no font/asset files exist in this repo, and none are required).
  --------------------------------------------------------------------- }
type
  TGlyph = array[0..6] of PChar;

const
  GLYPH_SPACE: TGlyph = ('.....', '.....', '.....', '.....', '.....', '.....', '.....');
  GLYPH_EQ:    TGlyph = ('.....', '.....', '#####', '.....', '#####', '.....', '.....');
  GLYPH_1:     TGlyph = ('..#..', '.##..', '..#..', '..#..', '..#..', '..#..', '.###.');
  GLYPH_2:     TGlyph = ('.###.', '#...#', '....#', '...#.', '..#..', '.#...', '#####');
  GLYPH_3:     TGlyph = ('.###.', '#...#', '....#', '..##.', '....#', '#...#', '.###.');
  GLYPH_A:     TGlyph = ('..#..', '.#.#.', '#...#', '#...#', '#####', '#...#', '#...#');
  GLYPH_B:     TGlyph = ('####.', '#...#', '#...#', '####.', '#...#', '#...#', '####.');
  GLYPH_C:     TGlyph = ('.####', '#....', '#....', '#....', '#....', '#....', '.####');
  GLYPH_E:     TGlyph = ('#####', '#....', '#....', '####.', '#....', '#....', '#####');
  GLYPH_F:     TGlyph = ('#####', '#....', '#....', '####.', '#....', '#....', '#....');
  GLYPH_G:     TGlyph = ('.####', '#....', '#....', '#.###', '#...#', '#...#', '.####');
  GLYPH_I:     TGlyph = ('#####', '..#..', '..#..', '..#..', '..#..', '..#..', '#####');
  GLYPH_K:     TGlyph = ('#...#', '#..#.', '#.#..', '##...', '#.#..', '#..#.', '#...#');
  GLYPH_L:     TGlyph = ('#....', '#....', '#....', '#....', '#....', '#....', '#####');
  GLYPH_N:     TGlyph = ('#...#', '##..#', '#.#.#', '#.#.#', '#..##', '#...#', '#...#');
  GLYPH_O:     TGlyph = ('.###.', '#...#', '#...#', '#...#', '#...#', '#...#', '.###.');
  GLYPH_P:     TGlyph = ('####.', '#...#', '#...#', '####.', '#....', '#....', '#....');
  GLYPH_R:     TGlyph = ('####.', '#...#', '#...#', '####.', '#.#..', '#..#.', '#...#');
  GLYPH_S:     TGlyph = ('.####', '#....', '#....', '.###.', '....#', '....#', '####.');
  GLYPH_T:     TGlyph = ('#####', '..#..', '..#..', '..#..', '..#..', '..#..', '..#..');
  GLYPH_W:     TGlyph = ('#...#', '#...#', '#...#', '#.#.#', '#.#.#', '##.##', '#...#');
  GLYPH_X:     TGlyph = ('#...#', '.#.#.', '..#..', '..#..', '..#..', '.#.#.', '#...#');

  FONT_COLS = 5;
  FONT_ROWS = 7;

function GetGlyph(c: Char): TGlyph;
begin
  case UpCase(c) of
    '=': Result := GLYPH_EQ;
    '1': Result := GLYPH_1;
    '2': Result := GLYPH_2;
    '3': Result := GLYPH_3;
    'A': Result := GLYPH_A;
    'B': Result := GLYPH_B;
    'C': Result := GLYPH_C;
    'E': Result := GLYPH_E;
    'F': Result := GLYPH_F;
    'G': Result := GLYPH_G;
    'I': Result := GLYPH_I;
    'K': Result := GLYPH_K;
    'L': Result := GLYPH_L;
    'N': Result := GLYPH_N;
    'O': Result := GLYPH_O;
    'P': Result := GLYPH_P;
    'R': Result := GLYPH_R;
    'S': Result := GLYPH_S;
    'T': Result := GLYPH_T;
    'W': Result := GLYPH_W;
    'X': Result := GLYPH_X;
  else
    Result := GLYPH_SPACE;
  end;
end;

function TextWidth(const text: PChar; scale: Integer): Integer;
begin
  Result := strlen(text) * (FONT_COLS + 1) * scale;
  if Result > 0 then
    Dec(Result, scale); // no trailing gap after the last character
end;

procedure DrawChar5x7(renderer: PSDL_Renderer; c: Char; x, y, scale: Integer);
var
  glyph: TGlyph;
  row, col: Integer;
  rect: TSDL_Rect;
  rowstr: PChar;
begin
  glyph := GetGlyph(c);
  for row := 0 to FONT_ROWS - 1 do
  begin
    rowstr := glyph[row];
    for col := 0 to FONT_COLS - 1 do
    begin
      if rowstr[col] = '#' then
      begin
        rect.x := x + col * scale;
        rect.y := y + row * scale;
        rect.w := scale;
        rect.h := scale;
        SDL_RenderFillRect(renderer, @rect);
      end;
    end;
  end;
end;

procedure DrawText5x7(renderer: PSDL_Renderer; const text: PChar; x, y, scale: Integer);
var
  i, cx: Integer;
begin
  cx := x;
  i := 0;
  while text[i] <> #0 do
  begin
    DrawChar5x7(renderer, text[i], cx, y, scale);
    cx := cx + (FONT_COLS + 1) * scale;
    Inc(i);
  end;
end;

{ ---------------------------------------------------------------------
  Renderer choices / box layout
  --------------------------------------------------------------------- }
type
  TChoice = record
    text_: PChar;
    cvarvalue: PChar;
    r, g, b: Byte;
  end;

const
  NUM_CHOICES = 3;
  CHOICES: array[0..NUM_CHOICES - 1] of TChoice = (
    (text_: 'SOFTWARE'; cvarvalue: 'soft'; r: 190; g: 70; b: 70),
    (text_: 'OPENGL 1'; cvarvalue: 'gl'; r: 70; g: 120; b: 190),
    (text_: 'OPENGL 2'; cvarvalue: 'gl2'; r: 70; g: 170; b: 100)
  );

  WIN_W = 360;
  WIN_H = 340;
  BOX_W = 280;
  BOX_H = 70;
  BOX_GAP = 18;
  BOX_TOP = 30;
  BOX_X = (WIN_W - BOX_W) div 2;

function BoxRect(index: Integer): TSDL_Rect;
begin
  Result.x := BOX_X;
  Result.y := BOX_TOP + index * (BOX_H + BOX_GAP);
  Result.w := BOX_W;
  Result.h := BOX_H;
end;

{ ---------------------------------------------------------------------
  config.cfg "vid_ref" rewrite
  --------------------------------------------------------------------- }
procedure WriteVidRefChoice(const cvarvalue: PChar);
const
  GAMEDIR = 'baseq2'; // mirrors qcommon/Common.pas's BASEDIRNAME
var
  dir, cfgPath: string;
  lines: TStringList;
  i: Integer;
  found: Boolean;
begin
  // basedir defaults to '.' (see Files.pas), i.e. resolved against the
  // current working directory the same way the engine itself resolves it.
  dir := IncludeTrailingPathDelimiter(GetCurrentDir) + GAMEDIR;
  cfgPath := IncludeTrailingPathDelimiter(dir) + 'config.cfg';

  lines := TStringList.Create;
  try
    if FileExists(cfgPath) then
      lines.LoadFromFile(cfgPath);

    found := False;
    for i := 0 to lines.Count - 1 do
    begin
      if Pos('set vid_ref ', lines[i]) = 1 then
      begin
        lines[i] := 'set vid_ref "' + string(cvarvalue) + '"';
        found := True;
        Break;
      end;
    end;
    if not found then
      lines.Add('set vid_ref "' + string(cvarvalue) + '"');

    if not DirectoryExists(dir) then
      ForceDirectories(dir);
    lines.SaveToFile(cfgPath);
  finally
    lines.Free;
  end;
end;

{ ---------------------------------------------------------------------
  Bypass check - never block a scripted/automated or dedicated-server
  launch behind an interactive picker.
  --------------------------------------------------------------------- }
function ShouldSkipLauncher: Boolean;
var
  i: Integer;
  arg: string;
begin
  Result := False;
  for i := 1 to ParamCount do
  begin
    arg := LowerCase(ParamStr(i));
    if (Pos('vid_ref', arg) > 0) or (Pos('dedicated', arg) > 0) then
    begin
      Result := True;
      Exit;
    end;
  end;
end;

{$IFDEF DARWIN}
{ ---------------------------------------------------------------------
  Native Qt6 picker (libqt6launcher.dylib, see sys/mac/qt6launcher.cpp
  and build_qt6launcher_mac_aarch64.sh). Loaded dynamically, exactly like
  sys/mac/vid_macos.pas loads the ref_*.dylib renderer plugins, so a
  macOS box without that dylib built/Qt6 installed just falls back to
  the SDL2 picker below instead of failing to boot.

  Returns the chosen index (0/1/2), -1 if the window was closed/escaped
  with no choice made, or -2 if the dylib isn't available at all (the
  caller should fall back to the SDL2 picker in that case).
  --------------------------------------------------------------------- }
type
  TQt6LauncherRunProc = function(argc: Integer; argv: PPAnsiChar): Integer; cdecl;

function TryQt6Picker: Integer;
var
  lib: TLibHandle;
  proc: TQt6LauncherRunProc;
  progName: AnsiString;
  argv: array[0..0] of PAnsiChar;
begin
  Result := -2;

  proc := TQt6LauncherRunProc(nativebridge.NativeBridge_LoadProc(
    'libqt6launcher.dylib', 'Qt6Launcher_Run', lib));
  if not Assigned(proc) then
    Exit;

  progName := AnsiString(ParamStr(0));
  argv[0] := PAnsiChar(progName);
  Result := proc(1, @argv[0]);

  nativebridge.NativeBridge_Unload(lib);
end;
{$ENDIF}

procedure Launcher_Run;
var
  window: PSDL_Window;
  renderer: PSDL_Renderer;
  event: TSDL_Event;
  running: Boolean;
  chosen: Integer;
  i, tw: Integer;
  rect: TSDL_Rect;
begin
  if ShouldSkipLauncher then
    Exit;

  {$IFDEF DARWIN}
  chosen := TryQt6Picker;
  if chosen <> -2 then
  begin
    if chosen >= 0 then
      WriteVidRefChoice(CHOICES[chosen].cvarvalue);
    Exit; // Qt6 picker handled it either way - don't also show the SDL2 one
  end;
  // else: libqt6launcher.dylib unavailable - fall through to SDL2 below
  {$ENDIF}

  if SDL_Init(SDL_INIT_VIDEO) <> 0 then
    Exit; // no display available - just boot with whatever's already on disk

  window := SDL_CreateWindow(PAnsiChar('Select Renderer'),
    SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED, WIN_W, WIN_H, SDL_WINDOW_SHOWN);
  if window = nil then
  begin
    SDL_Quit;
    Exit;
  end;

  renderer := SDL_CreateRenderer(window, -1, SDL_RENDERER_ACCELERATED);
  if renderer = nil then
    renderer := SDL_CreateRenderer(window, -1, SDL_RENDERER_SOFTWARE);
  if renderer = nil then
  begin
    SDL_DestroyWindow(window);
    SDL_Quit;
    Exit;
  end;

  chosen := -1;
  running := True;
  while running and (chosen = -1) do
  begin
    while SDL_PollEvent(@event) <> 0 do
    begin
      case event.type_ of
        SDL_QUITEV:
          running := False;
        SDL_KEYDOWN:
          case event.key.keysym.sym of
            SDLK_1: chosen := 0;
            SDLK_2: chosen := 1;
            SDLK_3: chosen := 2;
            SDLK_ESCAPE: running := False;
          end;
        SDL_MOUSEBUTTONDOWN:
          for i := 0 to NUM_CHOICES - 1 do
          begin
            rect := BoxRect(i);
            if (event.button.x >= rect.x) and (event.button.x < rect.x + rect.w) and
              (event.button.y >= rect.y) and (event.button.y < rect.y + rect.h) then
              chosen := i;
          end;
      end;
    end;

    SDL_SetRenderDrawColor(renderer, 24, 24, 28, 255);
    SDL_RenderClear(renderer);

    for i := 0 to NUM_CHOICES - 1 do
    begin
      rect := BoxRect(i);
      SDL_SetRenderDrawColor(renderer, CHOICES[i].r, CHOICES[i].g, CHOICES[i].b, 255);
      SDL_RenderFillRect(renderer, @rect);

      tw := TextWidth(CHOICES[i].text_, 4);
      DrawText5x7(renderer, CHOICES[i].text_,
        rect.x + (rect.w - tw) div 2,
        rect.y + (rect.h - FONT_ROWS * 4) div 2,
        4);
    end;

    SDL_SetRenderDrawColor(renderer, 210, 210, 210, 255);
    tw := TextWidth(PChar('CLICK A BOX OR PRESS 1 2 3'), 2);
    DrawText5x7(renderer, PChar('CLICK A BOX OR PRESS 1 2 3'), (WIN_W - tw) div 2, WIN_H - 50, 2);
    tw := TextWidth(PChar('ESC=SKIP'), 2);
    DrawText5x7(renderer, PChar('ESC=SKIP'), (WIN_W - tw) div 2, WIN_H - 28, 2);

    SDL_RenderPresent(renderer);
    SDL_Delay(16);
  end;

  SDL_DestroyRenderer(renderer);
  SDL_DestroyWindow(window);
  SDL_Quit;

  if chosen >= 0 then
    WriteVidRefChoice(CHOICES[chosen].cvarvalue);
end;

end.
