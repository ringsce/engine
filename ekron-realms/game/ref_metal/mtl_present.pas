unit mtl_present;

{ Minimal Metal swapchain presentation for macOS.

  Scope: a real CAMetalLayer-backed device/drawable swapchain that actually
  presents frames through Metal's command-buffer/commit path - but the 3D
  scene itself is still rendered by the existing OpenGL2/GLSL code in this
  directory (gl_rmain/gl_rsurf/etc, completely unmodified). Each frame the
  caller reads back the GL-rendered pixels (glReadPixels) and this unit
  uploads them straight into the next Metal drawable's own texture via
  replaceRegion, then presents+commits - no render pipeline, no shaders, no
  vertex buffers on the Metal side, just a real swapchain doing a real GPU
  texture upload and a real present.

  There is no Metal.framework Pascal binding anywhere in this toolchain, so
  this talks to Metal/CoreAnimation via FPC's RTL "objc" unit (objc_msgSend
  + friends) - the same low-level mechanism Apple's own Swift/Obj-C runtime
  bridging is built on. Only one message (replaceRegion:mipmapLevel:
  withBytes:bytesPerRow:) takes a struct argument (MTLRegion); every other
  call here is a plain zero/one-pointer-argument message, which is the
  least risky subset of Obj-C messaging to hand-bridge. }

{$mode delphi}

interface

uses
  SDL2;

function MTL_Init(win: PSDL_Window): Boolean;
procedure MTL_Shutdown;
procedure MTL_PresentBGRA(pixels: Pointer; width, height: Integer);

implementation

uses
  objc;

{$linkframework Metal}

type
  NSUInteger = QWord;

  MTLOrigin = record
    x, y, z: NSUInteger;
  end;
  MTLSize = record
    width, height, depth: NSUInteger;
  end;
  MTLRegion = record
    origin: MTLOrigin;
    size: MTLSize;
  end;

const
  MTLPixelFormatBGRA8Unorm = 80;

  // SDL_metal.h - not wrapped by the vendored sdl2.pas binding, declared
  // directly here against the same already-linked SDL2 library.
function SDL_Metal_CreateView(window: PSDL_Window): Pointer; cdecl; external;
procedure SDL_Metal_DestroyView(view: Pointer); cdecl; external;
function SDL_Metal_GetLayer(view: Pointer): id; cdecl; external;

function MTLCreateSystemDefaultDevice: id; cdecl; external name 'MTLCreateSystemDefaultDevice';

type
  TMsgSend_id_region_u_p_u = procedure(self_: id; sel: SEL; region: MTLRegion; level: NSUInteger; bytes: Pointer; bytesPerRow: NSUInteger); cdecl;

var
  metalView: Pointer = nil;
  metalLayer: id = nil;
  device: id = nil;
  queue: id = nil;

function SendId(self_: id; selName: PAnsiChar): id;
begin
  Result := objc_msgSend(self_, sel_registerName(selName));
end;

function SendIdArg(self_: id; selName: PAnsiChar; arg: id): id;
type
  TFn = function(self_: id; sel: SEL; arg: id): id; cdecl;
begin
  Result := TFn(@objc_msgSend)(self_, sel_registerName(selName), arg);
end;

procedure SendVoidIntArg(self_: id; selName: PAnsiChar; arg: NSUInteger);
type
  TFn = procedure(self_: id; sel: SEL; arg: NSUInteger); cdecl;
begin
  TFn(@objc_msgSend)(self_, sel_registerName(selName), arg);
end;

function MTL_Init(win: PSDL_Window): Boolean;
begin
  Result := False;

  metalView := SDL_Metal_CreateView(win);
  if metalView = nil then
    Exit;

  metalLayer := SDL_Metal_GetLayer(metalView);
  if metalLayer = nil then
    Exit;

  device := MTLCreateSystemDefaultDevice;
  if device = nil then
    Exit;

  SendIdArg(metalLayer, 'setDevice:', device);
  SendVoidIntArg(metalLayer, 'setPixelFormat:', MTLPixelFormatBGRA8Unorm);

  queue := SendId(device, 'newCommandQueue');
  if queue = nil then
    Exit;

  Result := True;
end;

procedure MTL_Shutdown;
begin
  if metalView <> nil then
  begin
    SDL_Metal_DestroyView(metalView);
    metalView := nil;
  end;
  metalLayer := nil;
  device := nil;
  queue := nil;
end;

procedure MTL_PresentBGRA(pixels: Pointer; width, height: Integer);
var
  drawable, tex, cmdBuf: id;
  region: MTLRegion;
begin
  if (metalLayer = nil) or (queue = nil) then
    Exit;

  drawable := SendId(metalLayer, 'nextDrawable');
  if drawable = nil then
    Exit;

  tex := SendId(drawable, 'texture');
  if tex = nil then
    Exit;

  region.origin.x := 0;
  region.origin.y := 0;
  region.origin.z := 0;
  region.size.width := width;
  region.size.height := height;
  region.size.depth := 1;

  TMsgSend_id_region_u_p_u(@objc_msgSend)(tex, sel_registerName('replaceRegion:mipmapLevel:withBytes:bytesPerRow:'),
    region, 0, pixels, width * 4);

  cmdBuf := SendId(queue, 'commandBuffer');
  if cmdBuf = nil then
    Exit;

  SendIdArg(cmdBuf, 'presentDrawable:', drawable);
  SendId(cmdBuf, 'commit');
end;

end.
