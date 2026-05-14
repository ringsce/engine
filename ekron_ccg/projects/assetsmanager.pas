unit AssetsManager;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Graphics, FPImage, FPReadPNG, FPReadJPEG, FPReadBMP;

type
  { TAssetsManager }
  TAssetsManager = class
  private
    FAssetsPath: string;
    FImageCache: TStringList; // Cache for loaded images
    function GetFullPath(const AFileName: string): string;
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

  // Create assets directory if it doesn't exist
  if not DirectoryExists(FAssetsPath) then
    ForceDirectories(FAssetsPath);
end;

destructor TAssetsManager.Destroy;
begin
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

function TAssetsManager.FileExists(const AFileName: string): Boolean;
begin
  Result := SysUtils.FileExists(GetFullPath(AFileName));
end;

function TAssetsManager.LoadImage(const AFileName: string): TBitmap;
var
  FullPath: string;
  FileExt: string;
begin
  Result := TBitmap.Create;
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
    FileExt := LowerCase(ExtractFileExt(FullPath));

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
