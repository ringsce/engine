unit AssetsManager;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Graphics, FPImage, FPReadPNG, FPReadJPEG, FPReadBMP,
  PK4Archive;

const
  // Must match pk4pack.lpr's DEFAULT_PK4_KEY - it's the same archive
  // format read and written on both ends.
  PK4_KEY = 'EkronOldLands-pk4-2026';

type
  { TAssetsManager }
  TAssetsManager = class
  private
    FAssetsPath: string;
    FImageCache: TStringList; // Cache for loaded images
    FPK4: TPK4Reader; // nil if no assets.pk4 was found next to the executable
    function GetFullPath(const AFileName: string): string;
    function GetPK4Name(const AFileName: string): string;
  public
    constructor Create(const AAssetsPath: string = 'assets');
    destructor Destroy; override;

    // Path management
    procedure SetAssetsPath(const APath: string);
    function GetAssetsPath: string;
    function FileExists(const AFileName: string): Boolean;

    // Image loading
    function LoadImage(const AFileName: string): TBitmap;
    function LoadImageCached(const AFileName: string): TBitmap;
    procedure ClearCache;

    // Resource path helpers
    function GetCardImagePath(const ACardName: string): string;
    function GetBackgroundPath(const AName: string): string;
    function GetSoundPath(const AName: string): string;

    // File listing
    function ListFiles(const APattern: string = '*.*'): TStringList;

    property AssetsPath: string read GetAssetsPath write SetAssetsPath;
  end;

function Assets: TAssetsManager;

implementation

var
  FGlobalAssets: TAssetsManager = nil;

function Assets: TAssetsManager;
begin
  if not Assigned(FGlobalAssets) then
    FGlobalAssets := TAssetsManager.Create;
  Result := FGlobalAssets;
end;

{ TAssetsManager }

constructor TAssetsManager.Create(const AAssetsPath: string);
var
  PK4Path: string;
begin
  inherited Create;
  FImageCache := TStringList.Create;
  FImageCache.OwnsObjects := True;

  // Default to 'assets' folder relative to executable
  if AAssetsPath = '' then
    FAssetsPath := ExtractFilePath(ParamStr(0)) + 'assets'
  else if ExtractFilePath(AAssetsPath) = '' then
    // Relative path
    FAssetsPath := ExtractFilePath(ParamStr(0)) + AAssetsPath
  else
    // Absolute path
    FAssetsPath := AAssetsPath;

  // Ensure path ends without separator
  FAssetsPath := ExcludeTrailingPathDelimiter(FAssetsPath);

  // If an assets.pk4 sits next to the executable, prefer it - everything
  // below falls back to the loose 'assets' folder when it's absent or
  // when a specific file isn't in it, so a build without a .pk4 keeps
  // working exactly as before (same "must always launch" spirit as the
  // rest of this codebase's asset/db/network fallbacks).
  PK4Path := ExtractFilePath(ParamStr(0)) + 'assets.pk4';
  if SysUtils.FileExists(PK4Path) then
  begin
    try
      FPK4 := TPK4Reader.Create(PK4Path, PK4_KEY);
    except
      on E: Exception do
      begin
        WriteLn('Could not open assets.pk4 (falling back to loose files): ', E.Message);
        FPK4 := nil;
      end;
    end;
  end;

  // Create assets directory if it doesn't exist (still wanted even with a
  // .pk4 present, since not everything may be packed into it).
  if not DirectoryExists(FAssetsPath) then
    ForceDirectories(FAssetsPath);
end;

destructor TAssetsManager.Destroy;
begin
  FPK4.Free;
  FImageCache.Free;
  inherited Destroy;
end;

procedure TAssetsManager.SetAssetsPath(const APath: string);
begin
  FAssetsPath := ExcludeTrailingPathDelimiter(APath);
  ClearCache; // Clear cache when path changes
end;

function TAssetsManager.GetAssetsPath: string;
begin
  Result := FAssetsPath;
end;

function TAssetsManager.GetFullPath(const AFileName: string): string;
begin
  if ExtractFilePath(AFileName) = '' then
    Result := IncludeTrailingPathDelimiter(FAssetsPath) + AFileName
  else
    Result := AFileName;
end;

// pk4 entries always use '/'-separated names (the zip spec requires it
// regardless of host OS) - callers on Windows may pass PathDelim ('\')
// in a relative name, so normalize before looking it up in the archive.
function TAssetsManager.GetPK4Name(const AFileName: string): string;
begin
  Result := StringReplace(AFileName, '\', '/', [rfReplaceAll]);
end;

function TAssetsManager.FileExists(const AFileName: string): Boolean;
begin
  if Assigned(FPK4) and FPK4.FileExists(GetPK4Name(AFileName)) then
    Exit(True);
  Result := SysUtils.FileExists(GetFullPath(AFileName));
end;

function TAssetsManager.LoadImage(const AFileName: string): TBitmap;
var
  FullPath: string;
  FileExt: string;
  PK4Name: string;
  Mem: TMemoryStream;
  Pic: TPicture;
begin
  Result := TBitmap.Create;
  FileExt := LowerCase(ExtractFileExt(AFileName));
  PK4Name := GetPK4Name(AFileName);

  if Assigned(FPK4) and FPK4.FileExists(PK4Name) then
  begin
    try
      if not ((FileExt = '.png') or (FileExt = '.jpg') or
              (FileExt = '.jpeg') or (FileExt = '.bmp')) then
        raise Exception.CreateFmt('Unsupported image format: %s', [FileExt]);

      Mem := TMemoryStream.Create;
      Pic := TPicture.Create;
      try
        FPK4.ExtractToStream(PK4Name, Mem);
        Mem.Position := 0;
        Pic.LoadFromStreamWithFileExt(Mem, FileExt);
        Result.Assign(Pic.Graphic);
      finally
        Pic.Free;
        Mem.Free;
      end;
      Exit;
    except
      on E: Exception do
      begin
        // Fall through to the loose-file path below rather than giving up -
        // same "must always launch" fallback philosophy as everywhere else
        // asset loading can fail in this codebase.
      end;
    end;
  end;

  FullPath := GetFullPath(AFileName);

  if not SysUtils.FileExists(FullPath) then
  begin
    // Return empty bitmap if file doesn't exist
    Result.Width := 100;
    Result.Height := 100;
    Result.Canvas.Brush.Color := clGray;
    Result.Canvas.FillRect(0, 0, 100, 100);
    Exit;
  end;

  try
    if (FileExt = '.png') or (FileExt = '.jpg') or
       (FileExt = '.jpeg') or (FileExt = '.bmp') then
    begin
      Result.LoadFromFile(FullPath);
    end
    else
      raise Exception.CreateFmt('Unsupported image format: %s', [FileExt]);
  except
    on E: Exception do
    begin
      // On error, create a placeholder
      Result.Width := 100;
      Result.Height := 100;
      Result.Canvas.Brush.Color := clRed;
      Result.Canvas.FillRect(0, 0, 100, 100);
      Result.Canvas.TextOut(10, 10, 'Error loading');
    end;
  end;
end;

function TAssetsManager.LoadImageCached(const AFileName: string): TBitmap;
var
  Index: Integer;
begin
  // Check if already cached
  Index := FImageCache.IndexOf(AFileName);

  if Index >= 0 then
  begin
    // Return cached image
    Result := TBitmap(FImageCache.Objects[Index]);
  end
  else
  begin
    // Load and cache
    Result := LoadImage(AFileName);
    FImageCache.AddObject(AFileName, Result);
  end;
end;

procedure TAssetsManager.ClearCache;
begin
  FImageCache.Clear;
end;

function TAssetsManager.GetCardImagePath(const ACardName: string): string;
begin
  Result := IncludeTrailingPathDelimiter(FAssetsPath) +
            'cards' + PathDelim + ACardName + '.png';
end;

function TAssetsManager.GetBackgroundPath(const AName: string): string;
begin
  Result := IncludeTrailingPathDelimiter(FAssetsPath) +
            'backgrounds' + PathDelim + AName + '.png';
end;

function TAssetsManager.GetSoundPath(const AName: string): string;
begin
  Result := IncludeTrailingPathDelimiter(FAssetsPath) +
            'sounds' + PathDelim + AName + '.wav';
end;

function TAssetsManager.ListFiles(const APattern: string): TStringList;
var
  SearchRec: TSearchRec;
  SearchPath: string;
begin
  Result := TStringList.Create;
  SearchPath := IncludeTrailingPathDelimiter(FAssetsPath) + APattern;

  if FindFirst(SearchPath, faAnyFile, SearchRec) = 0 then
  begin
    repeat
      if (SearchRec.Name <> '.') and (SearchRec.Name <> '..') and
         ((SearchRec.Attr and faDirectory) = 0) then
        Result.Add(SearchRec.Name);
    until FindNext(SearchRec) <> 0;
    FindClose(SearchRec);
  end;
end;

initialization

finalization
  if Assigned(FGlobalAssets) then
    FGlobalAssets.Free;

end.
