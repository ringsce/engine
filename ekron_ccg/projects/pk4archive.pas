unit PK4Archive;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Zipper;

type
  { Builds a .pk4 - a standard zip (via FPC's own Zipper unit) with the
    whole resulting archive then run through a symmetric stream cipher.
    Like id Software's own .pk3/.pk4 game asset packages, this isn't meant
    to withstand a determined attacker - it just keeps a double-click in
    Explorer/Finder or a generic unzip tool from opening the raw assets. }
  TPK4Writer = class
  private
    FZipper: TZipper;
    FKey: string;
  public
    constructor Create(const AKey: string);
    destructor Destroy; override;

    procedure AddFile(const ADiskPath, AArchiveName: string);
    // Recursively adds every file under AFolderPath, using '/'-separated
    // paths relative to AFolderPath (optionally rooted under AArchivePrefix)
    // as the in-archive names - the zip spec requires forward slashes
    // regardless of host OS. Skips OS litter (.DS_Store etc).
    procedure AddFolder(const AFolderPath: string; const AArchivePrefix: string = '');
    procedure SaveToFile(const APK4FileName: string);
  end;

  { Opens a .pk4 written by TPK4Writer: decrypts it into memory once, then
    serves individual entries on demand without ever touching a temp file
    on disk. }
  TPK4Reader = class
  private
    FKey: string;
    FDecryptedZip: TMemoryStream;
    FCurrentExtractStream: TMemoryStream;
    FNames: TStringList;

    procedure HandleOpenInputStream(Sender: TObject; var AStream: TStream);
    procedure HandleCloseInputStream(Sender: TObject; var AStream: TStream);
    procedure HandleCreateStream(Sender: TObject; var AStream: TStream;
      AItem: TFullZipFileEntry);
    procedure HandleDoneStream(Sender: TObject; var AStream: TStream;
      AItem: TFullZipFileEntry);
  public
    constructor Create(const APK4FileName, AKey: string);
    destructor Destroy; override;

    function FileExists(const AName: string): Boolean;
    function ExtractToStream(const AName: string; AStream: TStream): Boolean;
    function ExtractToBytes(const AName: string; out ABytes: TBytes): Boolean;

    property Names: TStringList read FNames;
  end;

implementation

{ ---- RC4: a small, self-contained stream cipher - no external crypto lib
  needed on any of the desktop/iOS/Android targets this project builds
  for. Same operation encrypts and decrypts (XOR with a keystream), so
  TPK4Writer and TPK4Reader share this code. ---- }

type
  TRC4Context = record
    S: array[0..255] of Byte;
    I, J: Byte;
  end;

procedure RC4Init(out Ctx: TRC4Context; const Key: string);
var
  i, j, tmp: Byte;
begin
  for i := 0 to 255 do Ctx.S[i] := i;
  j := 0;
  for i := 0 to 255 do
  begin
    j := (j + Ctx.S[i] + Ord(Key[(i mod Length(Key)) + 1])) and $FF;
    tmp := Ctx.S[i]; Ctx.S[i] := Ctx.S[j]; Ctx.S[j] := tmp;
  end;
  Ctx.I := 0;
  Ctx.J := 0;
end;

procedure RC4Process(var Ctx: TRC4Context; var Data; Len: PtrInt);
var
  p: PByte;
  k: PtrInt;
  tmp: Byte;
begin
  p := PByte(@Data);
  for k := 0 to Len - 1 do
  begin
    Ctx.I := (Ctx.I + 1) and $FF;
    Ctx.J := (Ctx.J + Ctx.S[Ctx.I]) and $FF;
    tmp := Ctx.S[Ctx.I]; Ctx.S[Ctx.I] := Ctx.S[Ctx.J]; Ctx.S[Ctx.J] := tmp;
    p[k] := p[k] xor Ctx.S[(Ctx.S[Ctx.I] + Ctx.S[Ctx.J]) and $FF];
  end;
end;

{ TPK4Writer }

constructor TPK4Writer.Create(const AKey: string);
begin
  inherited Create;
  if AKey = '' then
    raise Exception.Create('TPK4Writer requires a non-empty key');
  FKey := AKey;
  FZipper := TZipper.Create;
end;

destructor TPK4Writer.Destroy;
begin
  FZipper.Free;
  inherited Destroy;
end;

procedure TPK4Writer.AddFile(const ADiskPath, AArchiveName: string);
begin
  FZipper.Entries.AddFileEntry(ADiskPath, AArchiveName);
end;

procedure TPK4Writer.AddFolder(const AFolderPath: string; const AArchivePrefix: string);

  procedure Walk(const ADiskDir, AArchiveDir: string);
  var
    SearchRec: TSearchRec;
    SubDiskPath, SubArchiveName: string;
  begin
    if FindFirst(IncludeTrailingPathDelimiter(ADiskDir) + '*', faAnyFile, SearchRec) = 0 then
    try
      repeat
        if (SearchRec.Name = '.') or (SearchRec.Name = '..') or
           (SearchRec.Name = '.DS_Store') then
          Continue;

        SubDiskPath := IncludeTrailingPathDelimiter(ADiskDir) + SearchRec.Name;
        if AArchiveDir = '' then
          SubArchiveName := SearchRec.Name
        else
          SubArchiveName := AArchiveDir + '/' + SearchRec.Name;

        if (SearchRec.Attr and faDirectory) <> 0 then
          Walk(SubDiskPath, SubArchiveName)
        else
          AddFile(SubDiskPath, SubArchiveName);
      until FindNext(SearchRec) <> 0;
    finally
      FindClose(SearchRec);
    end;
  end;

begin
  Walk(AFolderPath, AArchivePrefix);
end;

procedure TPK4Writer.SaveToFile(const APK4FileName: string);
var
  ZipMem: TMemoryStream;
  OutFile: TFileStream;
  Ctx: TRC4Context;
begin
  ZipMem := TMemoryStream.Create;
  try
    FZipper.SaveToStream(ZipMem);

    if ZipMem.Size > 0 then
    begin
      RC4Init(Ctx, FKey);
      RC4Process(Ctx, ZipMem.Memory^, ZipMem.Size);
    end;

    OutFile := TFileStream.Create(APK4FileName, fmCreate);
    try
      ZipMem.Position := 0;
      OutFile.CopyFrom(ZipMem, ZipMem.Size);
    finally
      OutFile.Free;
    end;
  finally
    ZipMem.Free;
  end;
end;

{ TPK4Reader }

constructor TPK4Reader.Create(const APK4FileName, AKey: string);
var
  InFile: TFileStream;
  Ctx: TRC4Context;
  i: Integer;
  Lister: TUnZipper;
begin
  inherited Create;
  FKey := AKey;
  FNames := TStringList.Create;

  FDecryptedZip := TMemoryStream.Create;
  InFile := TFileStream.Create(APK4FileName, fmOpenRead or fmShareDenyWrite);
  try
    FDecryptedZip.CopyFrom(InFile, InFile.Size);
  finally
    InFile.Free;
  end;

  if FDecryptedZip.Size > 0 then
  begin
    RC4Init(Ctx, FKey);
    RC4Process(Ctx, FDecryptedZip.Memory^, FDecryptedZip.Size);
  end;

  // A throwaway TUnZipper just to list entry names - ExtractToStream below
  // creates its own fresh instance per call rather than reusing this one
  // (reusing a single TUnZipper across an Examine + later UnZipFiles call
  // corrupted its internal state and crashed - one TUnZipper, one
  // directory-read-and-done, is the pattern this library actually expects).
  Lister := TUnZipper.Create;
  try
    Lister.OnOpenInputStream := @HandleOpenInputStream;
    Lister.OnCloseInputStream := @HandleCloseInputStream;
    Lister.Examine;
    for i := 0 to Lister.Entries.Count - 1 do
      FNames.Add(Lister.Entries[i].ArchiveFileName);
  finally
    Lister.Free;
  end;
end;

destructor TPK4Reader.Destroy;
begin
  FDecryptedZip.Free;
  FNames.Free;
  inherited Destroy;
end;

procedure TPK4Reader.HandleOpenInputStream(Sender: TObject; var AStream: TStream);
begin
  // TUnZipper.CloseInput unconditionally does FreeAndNil(FZipStream) on
  // whatever we hand back here, regardless of OnCloseInputStream - handing
  // it FDecryptedZip directly would free our one persistent copy the
  // first time any operation (Examine or an extraction) finishes, making
  // every later use a use-after-free. Hand it a disposable copy instead;
  // FDecryptedZip itself is never touched or freed until our own Destroy.
  AStream := TMemoryStream.Create;
  FDecryptedZip.Position := 0;
  TMemoryStream(AStream).CopyFrom(FDecryptedZip, FDecryptedZip.Size);
  AStream.Position := 0;
end;

procedure TPK4Reader.HandleCloseInputStream(Sender: TObject; var AStream: TStream);
begin
  if AStream = nil then ;
  // Nothing to do - TUnZipper.CloseInput frees the disposable copy from
  // HandleOpenInputStream itself right after this callback returns.
end;

procedure TPK4Reader.HandleCreateStream(Sender: TObject; var AStream: TStream;
  AItem: TFullZipFileEntry);
begin
  if AItem = nil then ;
  FCurrentExtractStream := TMemoryStream.Create;
  AStream := FCurrentExtractStream;
end;

procedure TPK4Reader.HandleDoneStream(Sender: TObject; var AStream: TStream;
  AItem: TFullZipFileEntry);
begin
  if AItem = nil then ;
  // Leave FCurrentExtractStream alive - the caller (ExtractToStream) reads
  // it after UnZipFiles returns. Setting the local var to nil (a var
  // parameter of TUnZipper's own bookkeeping) stops it from being freed a
  // second time on our behalf.
  AStream := nil;
end;

function TPK4Reader.FileExists(const AName: string): Boolean;
begin
  Result := FNames.IndexOf(AName) >= 0;
end;

function TPK4Reader.ExtractToStream(const AName: string; AStream: TStream): Boolean;
var
  FileList: TStringList;
  Extractor: TUnZipper;
begin
  FCurrentExtractStream := nil;
  Extractor := TUnZipper.Create;
  FileList := TStringList.Create;
  try
    Extractor.OnOpenInputStream := @HandleOpenInputStream;
    Extractor.OnCloseInputStream := @HandleCloseInputStream;
    Extractor.OnCreateStream := @HandleCreateStream;
    Extractor.OnDoneStream := @HandleDoneStream;

    FileList.Add(AName);
    try
      Extractor.UnZipFiles(FileList);
    except
      on E: Exception do
      begin
        if Assigned(FCurrentExtractStream) then
          FreeAndNil(FCurrentExtractStream);
        raise;
      end;
    end;
  finally
    FileList.Free;
    Extractor.Free;
  end;

  Result := Assigned(FCurrentExtractStream);
  if Result then
  begin
    FCurrentExtractStream.Position := 0;
    AStream.CopyFrom(FCurrentExtractStream, FCurrentExtractStream.Size);
    FreeAndNil(FCurrentExtractStream);
  end;
end;

function TPK4Reader.ExtractToBytes(const AName: string; out ABytes: TBytes): Boolean;
var
  Mem: TMemoryStream;
begin
  Mem := TMemoryStream.Create;
  try
    Result := ExtractToStream(AName, Mem);
    if Result then
    begin
      SetLength(ABytes, Mem.Size);
      if Mem.Size > 0 then
        Move(Mem.Memory^, ABytes[0], Mem.Size);
    end;
  finally
    Mem.Free;
  end;
end;

end.
