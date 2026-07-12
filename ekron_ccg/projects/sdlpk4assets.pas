unit SDLPK4Assets;

{$mode objfpc}{$H+}

// Bridges PK4Archive (plain Classes/SysUtils, no LCL) into the SDL mobile
// client: loads textures and fonts straight out of an encrypted assets.pk4
// via SDL's memory-backed RWops, falling back to loose files on disk when
// the pk4 is missing or doesn't have the requested entry - same "must
// always launch" fallback philosophy as AssetsManager's desktop-side
// integration and the rest of this codebase's asset/db/network handling.

interface

uses
  Classes, SysUtils, SDL2, SDL2_image, SDL2_ttf, PK4Archive;

// Must match pk4pack.lpr's DEFAULT_PK4_KEY / AssetsManager's PK4_KEY -
// it's the same archive format read everywhere.
const
  PK4_KEY = 'EkronOldLands-pk4-2026';

// Looks for assets.pk4 next to the running executable (the app bundle
// root on iOS/Android, alongside the binary on desktop) and opens it if
// present. Safe to call once at startup; harmless if no pk4 exists.
procedure InitGamePK4;
procedure CloseGamePK4;

function PK4LoadTexture(ARenderer: PSDL_Renderer; const AArchiveName,
  AFallbackDiskPath: string): PSDL_Texture;

// Unlike textures (fully decoded into a texture immediately), SDL_ttf
// keeps reading from the source bytes for as long as the font is open -
// the caller must NOT expect the returned font to be usable if the pk4
// entry's bytes were freed, so this pins the raw font bytes for the
// process lifetime rather than freeing them after the call.
function PK4LoadFont(const AArchiveName, AFallbackDiskPath: string;
  APtSize: Integer): PTTF_Font;

implementation

var
  GamePK4: TPK4Reader = nil;
  PinnedFontBuffers: array of TBytes; // keeps font bytes alive for SDL_ttf

procedure InitGamePK4;
var
  PK4Path: string;
begin
  if Assigned(GamePK4) then Exit;
  PK4Path := ExtractFilePath(ParamStr(0)) + 'assets.pk4';
  if not FileExists(PK4Path) then Exit;
  try
    GamePK4 := TPK4Reader.Create(PK4Path, PK4_KEY);
  except
    on E: Exception do
    begin
      WriteLn('Could not open assets.pk4 (falling back to loose files): ', E.Message);
      GamePK4 := nil;
    end;
  end;
end;

procedure CloseGamePK4;
begin
  FreeAndNil(GamePK4);
  SetLength(PinnedFontBuffers, 0);
end;

function PK4LoadTexture(ARenderer: PSDL_Renderer; const AArchiveName,
  AFallbackDiskPath: string): PSDL_Texture;
var
  Bytes: TBytes;
  RW: PSDL_RWops;
begin
  Result := nil;
  if Assigned(GamePK4) and GamePK4.FileExists(AArchiveName) then
  begin
    try
      if GamePK4.ExtractToBytes(AArchiveName, Bytes) and (Length(Bytes) > 0) then
      begin
        RW := SDL_RWFromConstMem(@Bytes[0], Length(Bytes));
        if RW <> nil then
          Result := IMG_LoadTexture_RW(ARenderer, RW, 1); // freesrc=1: closes RW for us
      end;
    except
      on E: Exception do
        Result := nil; // fall through to the disk path below
    end;
  end;

  if Result = nil then
    Result := IMG_LoadTexture(ARenderer, PChar(AFallbackDiskPath));
end;

function PK4LoadFont(const AArchiveName, AFallbackDiskPath: string;
  APtSize: Integer): PTTF_Font;
var
  Bytes: TBytes;
  RW: PSDL_RWops;
  Idx: Integer;
begin
  Result := nil;
  if Assigned(GamePK4) and GamePK4.FileExists(AArchiveName) then
  begin
    try
      if GamePK4.ExtractToBytes(AArchiveName, Bytes) and (Length(Bytes) > 0) then
      begin
        // Pin these bytes for the process lifetime - TTF_OpenFontRW/FreeType
        // reads glyph data from this buffer lazily, not all at once, so it
        // must still be valid whenever text gets rendered later.
        Idx := Length(PinnedFontBuffers);
        SetLength(PinnedFontBuffers, Idx + 1);
        PinnedFontBuffers[Idx] := Bytes;

        RW := SDL_RWFromConstMem(@PinnedFontBuffers[Idx][0], Length(PinnedFontBuffers[Idx]));
        if RW <> nil then
          Result := TTF_OpenFontRW(RW, 1, APtSize); // freesrc=1: closes RW for us
      end;
    except
      on E: Exception do
        Result := nil; // fall through to the disk path below
    end;
  end;

  if Result = nil then
    Result := TTF_OpenFont(PChar(AFallbackDiskPath), APtSize);
end;

end.
