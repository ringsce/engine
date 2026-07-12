unit SDL3Compat;

{$mode objfpc}{$H+}

// SDL2-API-compatible wrappers backed by SDL3, covering just the
// signature/semantic changes that EkronGame/EkronMobileUI rely on:
//  - SDL_Rect (int) render calls vs SDL3's SDL_FRect-based render calls
//  - SDL_RenderCopy/SDL_RenderDrawRect/SDL_RenderDrawLine renamed in SDL3
//  - SDL_QueryTexture removed (texture w/h are public fields in SDL3)
//  - TTF_Init/SDL_RenderPresent returning Boolean instead of int/void
//  - TTF_RenderUTF8_Blended needs an explicit length in SDL3
//  - SDL_GetTicks returning UInt64 instead of UInt32

interface

uses
  ctypes, SDL3, SDL3_ttf;

function SDL_RenderFillRect(renderer: PSDL_Renderer; rect: PSDL_Rect): cint;
function SDL_RenderDrawRect(renderer: PSDL_Renderer; rect: PSDL_Rect): cint;
function SDL_RenderCopy(renderer: PSDL_Renderer; texture: PSDL_Texture; srcrect, dstrect: PSDL_Rect): cint;
function SDL_RenderDrawLine(renderer: PSDL_Renderer; x1, y1, x2, y2: cint): cint;
function SDL_QueryTexture(texture: PSDL_Texture; format, access: Pointer; w, h: pcint): cint;
procedure SDL_RenderPresent(renderer: PSDL_Renderer);
procedure SDL_FreeSurface(surface: PSDL_Surface);
function TTF_Init: cint;
function TTF_RenderUTF8_Blended(font: PTTF_Font; text: PAnsiChar; fg: TSDL_Color): PSDL_Surface;
function SDL_GetTicks: UInt32;

implementation

function ToFRect(rect: PSDL_Rect; out frect: TSDL_FRect): PSDL_FRect;
begin
  if rect = nil then
    Result := nil
  else
  begin
    SDL_RectToFRect(rect, @frect);
    Result := @frect;
  end;
end;

function SDL_RenderFillRect(renderer: PSDL_Renderer; rect: PSDL_Rect): cint;
var
  frect: TSDL_FRect;
begin
  if SDL3.SDL_RenderFillRect(renderer, ToFRect(rect, frect)) then Result := 0 else Result := -1;
end;

function SDL_RenderDrawRect(renderer: PSDL_Renderer; rect: PSDL_Rect): cint;
var
  frect: TSDL_FRect;
begin
  if SDL3.SDL_RenderRect(renderer, ToFRect(rect, frect)) then Result := 0 else Result := -1;
end;

function SDL_RenderCopy(renderer: PSDL_Renderer; texture: PSDL_Texture; srcrect, dstrect: PSDL_Rect): cint;
var
  fsrc, fdst: TSDL_FRect;
begin
  if SDL3.SDL_RenderTexture(renderer, texture, ToFRect(srcrect, fsrc), ToFRect(dstrect, fdst)) then
    Result := 0
  else
    Result := -1;
end;

function SDL_RenderDrawLine(renderer: PSDL_Renderer; x1, y1, x2, y2: cint): cint;
begin
  if SDL3.SDL_RenderLine(renderer, x1, y1, x2, y2) then Result := 0 else Result := -1;
end;

function SDL_QueryTexture(texture: PSDL_Texture; format, access: Pointer; w, h: pcint): cint;
begin
  if texture = nil then Exit(-1);
  if w <> nil then w^ := texture^.w;
  if h <> nil then h^ := texture^.h;
  Result := 0;
end;

procedure SDL_RenderPresent(renderer: PSDL_Renderer);
begin
  SDL3.SDL_RenderPresent(renderer);
end;

procedure SDL_FreeSurface(surface: PSDL_Surface);
begin
  SDL3.SDL_DestroySurface(surface);
end;

function TTF_Init: cint;
begin
  if SDL3_ttf.TTF_Init then Result := 0 else Result := -1;
end;

function TTF_RenderUTF8_Blended(font: PTTF_Font; text: PAnsiChar; fg: TSDL_Color): PSDL_Surface;
var
  len: csize_t;
begin
  len := 0;
  if text <> nil then
    while text[len] <> #0 do Inc(len);
  Result := SDL3_ttf.TTF_RenderText_Blended(font, text, len, fg);
end;

function SDL_GetTicks: UInt32;
begin
  Result := UInt32(SDL3.SDL_GetTicks);
end;

end.
