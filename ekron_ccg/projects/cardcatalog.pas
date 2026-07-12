unit CardCatalog;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fphttpclient, opensslsockets, fpjson, jsonparser,
  EkronGame, APIConfig;

type
  TCardCatalogEntry = record
    Id: Integer;
    CardType: TCardType;
    Name: string;
    Cost: Integer;
    Attack: Integer;
    Defense: Integer;
    ImageUrl: string;   // as given by the manifest; '' for entries with no remote art
    ImageHash: string;
  end;
  TCardCatalogEntryArray = array of TCardCatalogEntry;

  TCatalogStatus = (csIdle, csFetchingManifest, csDownloadingAssets, csReady, csFailed);

  TCatalogProgressEvent = procedure(ADone, ATotal: Integer) of object;
  TCatalogReadyEvent = procedure(ASuccess: Boolean; const AErrorMessage: string) of object;

  { TCardCatalogManager }
  TCardCatalogManager = class
  private
    FCacheDir: string;
    FBaseURL: string;
    FEntries: TCardCatalogEntryArray;
    FManifestVersion: string;
    FStatus: TCatalogStatus;
    FLastErrorMessage: string;

    FOnProgress: TCatalogProgressEvent;
    FOnReady: TCatalogReadyEvent;

    // Written by the worker thread, only read/applied via Synchronize (main thread).
    FPendingVersion: string;
    FPendingEntries: TCardCatalogEntryArray;
    FProgressDone: Integer;
    FProgressTotal: Integer;

    function GetHashSidecarPath(const AEntry: TCardCatalogEntry): string;
    function LoadCachedManifest: Boolean;
    procedure SaveCachedManifest(const AVersion: string; const AEntries: TCardCatalogEntryArray);

    // Called on the worker thread.
    function FetchManifestSync(out AVersion: string; out AEntries: TCardCatalogEntryArray;
                                out AErrorMsg: string): Boolean;
    function AssetNeedsDownload(const AEntry: TCardCatalogEntry): Boolean;
    function DownloadAsset(const AEntry: TCardCatalogEntry): Boolean;

    // Synchronize callbacks (run on the main thread).
    procedure ApplyPendingManifest;
    procedure NotifyProgress;
    procedure NotifyReadySuccess;
    procedure NotifyReadyFailed;
  public
    constructor Create(const ACacheDir: string; const ABaseURL: string);
    destructor Destroy; override;

    // Kicks off a background fetch-manifest + download-missing-assets pass.
    // Safe to call repeatedly; ignored while already running.
    procedure StartAsyncRefresh;

    // Call once per frame from the main loop; drains worker-thread callbacks.
    procedure Update;

    function LoadDefaultCatalog: Boolean;

    function EntryCount: Integer;
    function GetEntry(AIndex: Integer): TCardCatalogEntry;
    function GetImagePath(const AEntry: TCardCatalogEntry): string;

    property Status: TCatalogStatus read FStatus;
    property ManifestVersion: string read FManifestVersion;
    property OnProgress: TCatalogProgressEvent read FOnProgress write FOnProgress;
    property OnReady: TCatalogReadyEvent read FOnReady write FOnReady;
  end;

function DefaultCardDefs: TCardCatalogEntryArray;
function CreateEkronCardFromEntry(const AEntry: TCardCatalogEntry): TEkronCard;

// Global singleton, mirroring AssetsManager.pas's `Assets` accessor pattern.
// (Named `Catalog`, not `CardCatalog`, to avoid colliding with this unit's
// own name - a same-named function silently fails to resolve as an
// identifier for callers.)
function Catalog: TCardCatalogManager;

implementation

var
  FGlobalCardCatalog: TCardCatalogManager = nil;

function StrToCardType(const S: string): TCardType;
begin
  if S = 'weapon' then Result := ctWeapon
  else if S = 'effect' then Result := ctEffect
  else if S = 'ally' then Result := ctAlly
  else if S = 'villain' then Result := ctVillain
  else Result := ctHero;
end;

function CardTypeToStr(T: TCardType): string;
begin
  case T of
    ctWeapon:  Result := 'weapon';
    ctEffect:  Result := 'effect';
    ctAlly:    Result := 'ally';
    ctVillain: Result := 'villain';
  else
    Result := 'hero';
  end;
end;

function MakeEntry(AId: Integer; ACardType: TCardType; const AName: string;
                    ACost, AAttack, ADefense: Integer): TCardCatalogEntry;
begin
  Result.Id := AId;
  Result.CardType := ACardType;
  Result.Name := AName;
  Result.Cost := ACost;
  Result.Attack := AAttack;
  Result.Defense := ADefense;
  Result.ImageUrl := '';
  Result.ImageHash := '';
end;

function DefaultCardDefs: TCardCatalogEntryArray;
begin
  // The exact hardcoded hand previously in EkronMobileUI.InitializeGame,
  // kept as the offline/first-run fallback so the game works with zero
  // backend changes.
  SetLength(Result, 7);
  Result[0] := MakeEntry(1, ctHero,    'Warrior',  3, 4, 3);
  Result[1] := MakeEntry(2, ctWeapon,  'Sword',    2, 3, 0);
  Result[2] := MakeEntry(3, ctEffect,  'Fireball', 4, 0, 0);
  Result[3] := MakeEntry(4, ctAlly,    'Archer',   2, 2, 2);
  Result[4] := MakeEntry(5, ctVillain, 'Dark Lord',5, 5, 4);
  Result[5] := MakeEntry(6, ctHero,    'Knight',   3, 3, 4);
  Result[6] := MakeEntry(7, ctWeapon,  'Axe',      3, 4, 0);
end;

function CreateEkronCardFromEntry(const AEntry: TCardCatalogEntry): TEkronCard;
begin
  Result := TEkronCard.Create(AEntry.CardType, AEntry.Name, AEntry.Cost,
                               AEntry.Attack, AEntry.Defense);
  Result.Id := AEntry.Id;
end;

function Catalog: TCardCatalogManager;
begin
  if not Assigned(FGlobalCardCatalog) then
    FGlobalCardCatalog := TCardCatalogManager.Create('assets/cards_cache',
      GetAPIConfig(apStandard).BaseURL);
  Result := FGlobalCardCatalog;
end;

{ TCardCatalogManager }

function ParseManifestJSONText(const AJSONText: string; out AVersion: string;
                                out AEntries: TCardCatalogEntryArray;
                                out AErrorMsg: string): Boolean;
var
  JSONData: TJSONData;
  JSONObj: TJSONObject;
  CardsArr: TJSONArray;
  ItemObj: TJSONObject;
  i: Integer;
begin
  Result := False;
  AErrorMsg := '';
  SetLength(AEntries, 0);
  AVersion := '';

  if Trim(AJSONText) = '' then
  begin
    AErrorMsg := 'Empty manifest';
    Exit;
  end;

  try
    JSONData := GetJSON(AJSONText);
    try
      if not (JSONData is TJSONObject) then
      begin
        AErrorMsg := 'Unexpected manifest format';
        Exit;
      end;
      JSONObj := TJSONObject(JSONData);
      AVersion := JSONObj.Get('version', '');

      if JSONObj.IndexOfName('cards') < 0 then
      begin
        AErrorMsg := 'Manifest missing "cards" array';
        Exit;
      end;

      CardsArr := JSONObj.Arrays['cards'];
      SetLength(AEntries, CardsArr.Count);
      for i := 0 to CardsArr.Count - 1 do
      begin
        ItemObj := TJSONObject(CardsArr.Items[i]);
        AEntries[i].Id        := ItemObj.Get('id', 0);
        AEntries[i].CardType  := StrToCardType(ItemObj.Get('type', 'hero'));
        AEntries[i].Name      := ItemObj.Get('name', '');
        AEntries[i].Cost      := ItemObj.Get('cost', 0);
        AEntries[i].Attack    := ItemObj.Get('attack', 0);
        AEntries[i].Defense   := ItemObj.Get('defense', 0);
        AEntries[i].ImageUrl  := ItemObj.Get('imageUrl', '');
        AEntries[i].ImageHash := ItemObj.Get('imageHash', '');
      end;
      Result := True;
    finally
      JSONData.Free;
    end;
  except
    on E: Exception do
      AErrorMsg := 'Failed to parse manifest: ' + E.Message;
  end;
end;

constructor TCardCatalogManager.Create(const ACacheDir: string; const ABaseURL: string);
begin
  inherited Create;
  FCacheDir := ACacheDir;
  FBaseURL := ABaseURL;
  FStatus := csIdle;
  if not LoadCachedManifest then
    LoadDefaultCatalog;
end;

destructor TCardCatalogManager.Destroy;
begin
  inherited Destroy;
end;

function TCardCatalogManager.LoadDefaultCatalog: Boolean;
begin
  FEntries := DefaultCardDefs;
  FManifestVersion := 'default';
  FStatus := csReady;
  Result := True;
end;

function TCardCatalogManager.LoadCachedManifest: Boolean;
var
  SL: TStringList;
  Path, Version, ErrMsg: string;
  Entries: TCardCatalogEntryArray;
begin
  Result := False;
  Path := FCacheDir + PathDelim + 'manifest.json';
  if not SysUtils.FileExists(Path) then Exit;

  SL := TStringList.Create;
  try
    try
      SL.LoadFromFile(Path);
    except
      Exit;
    end;
    if ParseManifestJSONText(SL.Text, Version, Entries, ErrMsg) then
    begin
      FEntries := Entries;
      FManifestVersion := Version;
      FStatus := csReady;
      Result := True;
    end;
  finally
    SL.Free;
  end;
end;

procedure TCardCatalogManager.SaveCachedManifest(const AVersion: string;
  const AEntries: TCardCatalogEntryArray);
var
  Root: TJSONObject;
  CardsArr: TJSONArray;
  ItemObj: TJSONObject;
  i: Integer;
  SL: TStringList;
begin
  Root := TJSONObject.Create;
  try
    Root.Add('version', AVersion);
    CardsArr := TJSONArray.Create;
    for i := 0 to High(AEntries) do
    begin
      ItemObj := TJSONObject.Create;
      ItemObj.Add('id', AEntries[i].Id);
      ItemObj.Add('type', CardTypeToStr(AEntries[i].CardType));
      ItemObj.Add('name', AEntries[i].Name);
      ItemObj.Add('cost', AEntries[i].Cost);
      ItemObj.Add('attack', AEntries[i].Attack);
      ItemObj.Add('defense', AEntries[i].Defense);
      ItemObj.Add('imageUrl', AEntries[i].ImageUrl);
      ItemObj.Add('imageHash', AEntries[i].ImageHash);
      CardsArr.Add(ItemObj);
    end;
    Root.Add('cards', CardsArr);

    ForceDirectories(FCacheDir);
    SL := TStringList.Create;
    try
      SL.Text := Root.FormatJSON;
      SL.SaveToFile(FCacheDir + PathDelim + 'manifest.json');
    finally
      SL.Free;
    end;
  finally
    Root.Free;
  end;
end;

function TCardCatalogManager.FetchManifestSync(out AVersion: string;
  out AEntries: TCardCatalogEntryArray; out AErrorMsg: string): Boolean;
var
  Client: TFPHTTPClient;
  ResponseStr: string;
begin
  Result := False;
  AErrorMsg := '';
  AVersion := '';
  SetLength(AEntries, 0);

  Client := TFPHTTPClient.Create(nil);
  try
    Client.AddHeader('Accept', 'application/json');
    try
      ResponseStr := Client.Get(FBaseURL + CardsManifestEndpoint);
    except
      on E: Exception do
      begin
        AErrorMsg := 'HTTP error: ' + E.Message;
        Exit;
      end;
    end;
  finally
    Client.Free;
  end;

  Result := ParseManifestJSONText(ResponseStr, AVersion, AEntries, AErrorMsg);
end;

function TCardCatalogManager.GetHashSidecarPath(const AEntry: TCardCatalogEntry): string;
begin
  Result := FCacheDir + PathDelim + IntToStr(AEntry.Id) + '.hash';
end;

function TCardCatalogManager.GetImagePath(const AEntry: TCardCatalogEntry): string;
begin
  Result := FCacheDir + PathDelim + IntToStr(AEntry.Id) + '.png';
end;

function TCardCatalogManager.AssetNeedsDownload(const AEntry: TCardCatalogEntry): Boolean;
var
  SL: TStringList;
  CachedHash: string;
begin
  if AEntry.ImageUrl = '' then Exit(False);
  if not SysUtils.FileExists(GetImagePath(AEntry)) then Exit(True);

  CachedHash := '';
  if SysUtils.FileExists(GetHashSidecarPath(AEntry)) then
  begin
    SL := TStringList.Create;
    try
      SL.LoadFromFile(GetHashSidecarPath(AEntry));
      if SL.Count > 0 then CachedHash := Trim(SL[0]);
    finally
      SL.Free;
    end;
  end;
  Result := (AEntry.ImageHash <> '') and (CachedHash <> AEntry.ImageHash);
end;

function TCardCatalogManager.DownloadAsset(const AEntry: TCardCatalogEntry): Boolean;
var
  Client: TFPHTTPClient;
  FS: TFileStream;
  URL, DestPath, TmpPath: string;
  HashList: TStringList;
begin
  Result := False;
  if AEntry.ImageUrl = '' then Exit;

  URL := AEntry.ImageUrl;
  if (Pos('http://', URL) <> 1) and (Pos('https://', URL) <> 1) then
    URL := FBaseURL + URL;

  DestPath := GetImagePath(AEntry);
  TmpPath  := DestPath + '.part';
  ForceDirectories(ExtractFilePath(DestPath));

  Client := TFPHTTPClient.Create(nil);
  try
    try
      FS := TFileStream.Create(TmpPath, fmCreate);
      try
        Client.Get(URL, FS);
      finally
        FS.Free;
      end;

      if SysUtils.FileExists(DestPath) then
        DeleteFile(DestPath);
      RenameFile(TmpPath, DestPath);

      if AEntry.ImageHash <> '' then
      begin
        HashList := TStringList.Create;
        try
          HashList.Add(AEntry.ImageHash);
          HashList.SaveToFile(GetHashSidecarPath(AEntry));
        finally
          HashList.Free;
        end;
      end;
      Result := True;
    except
      on E: Exception do
      begin
        if SysUtils.FileExists(TmpPath) then DeleteFile(TmpPath);
        Result := False;
      end;
    end;
  finally
    Client.Free;
  end;
end;

procedure TCardCatalogManager.ApplyPendingManifest;
begin
  FEntries := FPendingEntries;
  FManifestVersion := FPendingVersion;
  SaveCachedManifest(FManifestVersion, FEntries);
  FStatus := csDownloadingAssets;
end;

procedure TCardCatalogManager.NotifyProgress;
begin
  if Assigned(FOnProgress) then
    FOnProgress(FProgressDone, FProgressTotal);
end;

procedure TCardCatalogManager.NotifyReadySuccess;
begin
  FStatus := csReady;
  if Assigned(FOnReady) then
    FOnReady(True, '');
end;

procedure TCardCatalogManager.NotifyReadyFailed;
begin
  FStatus := csFailed;
  if Length(FEntries) = 0 then
    LoadDefaultCatalog;
  if Assigned(FOnReady) then
    FOnReady(False, FLastErrorMessage);
end;

function TCardCatalogManager.EntryCount: Integer;
begin
  Result := Length(FEntries);
end;

function TCardCatalogManager.GetEntry(AIndex: Integer): TCardCatalogEntry;
begin
  Result := FEntries[AIndex];
end;

procedure TCardCatalogManager.Update;
begin
  CheckSynchronize(0);
end;

type
  { TCardDownloadThread }
  TCardDownloadThread = class(TThread)
  private
    FManager: TCardCatalogManager;
  protected
    procedure Execute; override;
  public
    constructor Create(AManager: TCardCatalogManager);
  end;

constructor TCardDownloadThread.Create(AManager: TCardCatalogManager);
begin
  inherited Create(True); // create suspended
  FreeOnTerminate := True;
  FManager := AManager;
  Start;
end;

procedure TCardDownloadThread.Execute;
var
  Version, ErrMsg: string;
  Entries: TCardCatalogEntryArray;
  i, Downloaded: Integer;
begin
  if not FManager.FetchManifestSync(Version, Entries, ErrMsg) then
  begin
    FManager.FLastErrorMessage := ErrMsg;
    Synchronize(@FManager.NotifyReadyFailed);
    Exit;
  end;

  FManager.FPendingVersion := Version;
  FManager.FPendingEntries := Entries;
  Synchronize(@FManager.ApplyPendingManifest);

  Downloaded := 0;
  for i := 0 to High(Entries) do
  begin
    if Terminated then Break;
    if FManager.AssetNeedsDownload(Entries[i]) then
      FManager.DownloadAsset(Entries[i]);
    Inc(Downloaded);
    FManager.FProgressDone := Downloaded;
    FManager.FProgressTotal := Length(Entries);
    Synchronize(@FManager.NotifyProgress);
  end;

  Synchronize(@FManager.NotifyReadySuccess);
end;

procedure TCardCatalogManager.StartAsyncRefresh;
begin
  if FStatus in [csFetchingManifest, csDownloadingAssets] then Exit;
  FStatus := csFetchingManifest;
  TCardDownloadThread.Create(Self);
end;

initialization

finalization
  if Assigned(FGlobalCardCatalog) then
    FGlobalCardCatalog.Free;

end.
