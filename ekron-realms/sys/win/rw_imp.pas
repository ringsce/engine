unit rw_imp;

{ Windows presentation layer for the software renderer (game/ref_soft).

  Implements the classic Quake2 SWimp_* contract that r_main.pas calls into:
  Init/Shutdown/SetMode/SetPalette/EndFrame/AppActivate. Ported from
  sys/mac/rw_imp.pas and sys/linux/rw_imp.pas - the logic is pure SDL2,
  identical on every platform. There is no SDL window created anywhere else
  in this codebase's active Windows path (vid_dll.pas declares a QuakeWindow
  handle but nothing ever calls SDL_CreateWindow), so this unit owns its own
  SDL window, renderer and texture end to end - matching how the original
  DOS/Win32 renderer DLLs each independently owned their presentation
  surface. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, q_shared, ref, r_local;

function SWimp_Init(hInstance: Pointer; wndProc: Pointer): QBoolean; cdecl;
procedure SWimp_Shutdown; cdecl;
function SWimp_SetMode(pWidth, pHeight: PInteger; Mode: Integer; FullScreen: QBoolean): rserr_t; cdecl;
procedure SWimp_SetPalette(Palette: PByteArray); cdecl;
procedure SWimp_EndFrame; cdecl;
procedure SWimp_AppActivate(Active: QBoolean); cdecl;

implementation

uses
  SDL2, r_main;

var
  win: PSDL_Window = nil;
  renderer: PSDL_Renderer = nil;
  tex: PSDL_Texture = nil;
  palette: array[0..255, 0..3] of Byte;
  rgbaScratch: PByte = nil;
  rgbaScratchSize: Integer = 0;

function SWimp_Init(hInstance: Pointer; wndProc: Pointer): QBoolean; cdecl;
begin
  SDL_InitSubSystem(SDL_INIT_VIDEO);
  FillChar(palette, SizeOf(palette), 0);
  Result := True;
end;

procedure DestroySurface;
begin
  if tex <> nil then
  begin
    SDL_DestroyTexture(tex);
    tex := nil;
  end;
  if renderer <> nil then
  begin
    SDL_DestroyRenderer(renderer);
    renderer := nil;
  end;
  if win <> nil then
  begin
    SDL_DestroyWindow(win);
    win := nil;
  end;
  if vid.buffer <> nil then
  begin
    FreeMem(vid.buffer);
    vid.buffer := nil;
  end;
  if rgbaScratch <> nil then
  begin
    FreeMem(rgbaScratch);
    rgbaScratch := nil;
    rgbaScratchSize := 0;
  end;
end;

procedure SWimp_Shutdown; cdecl;
begin
  DestroySurface;
end;

function SWimp_SetMode(pWidth, pHeight: PInteger; Mode: Integer; FullScreen: QBoolean): rserr_t; cdecl;
begin
  if not ri.Vid_GetModeInfo(pWidth, pHeight, Mode) then
  begin
    Result := rserr_invalid_mode;
    Exit;
  end;

  DestroySurface;

  win := SDL_CreateWindow('Ekron Realms',
    SDL_WINDOWPOS_UNDEFINED, SDL_WINDOWPOS_UNDEFINED,
    pWidth^, pHeight^, SDL_WINDOW_SHOWN);
  if win = nil then
  begin
    Result := rserr_unknown;
    Exit;
  end;

  renderer := SDL_CreateRenderer(win, -1, 0);
  if renderer = nil then
  begin
    DestroySurface;
    Result := rserr_unknown;
    Exit;
  end;

  tex := SDL_CreateTexture(renderer, SDL_PIXELFORMAT_RGBA32,
    SDL_TEXTUREACCESS_STREAMING, pWidth^, pHeight^);
  if tex = nil then
  begin
    DestroySurface;
    Result := rserr_unknown;
    Exit;
  end;

  GetMem(vid.buffer, pWidth^ * pHeight^);
  FillChar(vid.buffer^, pWidth^ * pHeight^, 0);
  vid.rowbytes := pWidth^;
  vid.width := pWidth^;
  vid.height := pHeight^;

  rgbaScratchSize := pWidth^ * pHeight^ * 4;
  GetMem(rgbaScratch, rgbaScratchSize);
  FillChar(rgbaScratch^, rgbaScratchSize, 0);

  // no real fullscreen support yet; degrade gracefully to windowed
  if FullScreen then
    Result := rserr_invalid_fullscreen
  else
    Result := rserr_ok;
end;

procedure SWimp_SetPalette(Palette: PByteArray); cdecl;
begin
  if Palette = nil then Exit;
  Move(Palette^, palette, SizeOf(palette));
end;

procedure SWimp_EndFrame; cdecl;
var
  i: Integer;
  idx: Byte;
  src: PByte;
  dst: PByte;
begin
  if (tex = nil) or (vid.buffer = nil) then Exit;

  src := vid.buffer;
  dst := rgbaScratch;
  for i := 0 to (vid.width * vid.height) - 1 do
  begin
    idx := src^;
    dst[0] := palette[idx][0];
    dst[1] := palette[idx][1];
    dst[2] := palette[idx][2];
    dst[3] := palette[idx][3];
    Inc(src);
    Inc(dst, 4);
  end;

  SDL_UpdateTexture(tex, nil, rgbaScratch, vid.width * 4);
  SDL_RenderCopy(renderer, tex, nil, nil);
  SDL_RenderPresent(renderer);
end;

procedure SWimp_AppActivate(Active: QBoolean); cdecl;
begin
  // window focus is already handled by the host engine's SDL event loop
end;

end.
