unit Pk4;

{ Reads standard ZIP-format ".pk4" archives (created with any compliant zip
  tool: `zip`, 7-Zip, Finder/Explorer "compress", etc.) and extracts their
  contents to a scratch directory on disk. The extracted directory is then
  added to the engine's search path like any ordinary game directory, so
  the rest of the filesystem code (FS_FOpenFile, FS_Read, direct FileRead
  callers in cl_cin.pas/snd_dma.pas/sv_user.pas, ...) needs no changes at
  all: it just sees plain files.

  Decompression uses the vendored paszlib inflate units (zbase/zinflate/
  infblock/infcodes/inffast/inftrees/infutil/adler), which are pure Pascal
  with no platform or C-library dependency, so this cross-compiles cleanly
  for macOS, Linux and Windows aarch64 from the same source. }

{$mode objfpc}{$H+}

interface

function PK4_ExtractToDir(pk4Path: PChar; destDir: PChar): Boolean;

implementation

uses
  SysUtils, Common, zbase, zinflate;

const
  EOCD_SIG = $06054b50;
  CDFH_SIG = $02014b50;
  LFH_SIG  = $04034b50;
  EOCD_SCAN_MAX = 22 + 65535;
  METHOD_STORED  = 0;
  METHOD_DEFLATE = 8;

type
  TLocalFileHeader = packed record
    signature: LongWord;
    versionNeeded: Word;
    flags: Word;
    method: Word;
    modTime: Word;
    modDate: Word;
    crc32: LongWord;
    compressedSize: LongWord;
    uncompressedSize: LongWord;
    nameLen: Word;
    extraLen: Word;
  end;

  TCentralDirHeader = packed record
    signature: LongWord;
    versionMadeBy: Word;
    versionNeeded: Word;
    flags: Word;
    method: Word;
    modTime: Word;
    modDate: Word;
    crc32: LongWord;
    compressedSize: LongWord;
    uncompressedSize: LongWord;
    nameLen: Word;
    extraLen: Word;
    commentLen: Word;
    diskStart: Word;
    internalAttrs: Word;
    externalAttrs: LongWord;
    localHeaderOffset: LongWord;
  end;

  TEOCDRecord = packed record
    signature: LongWord;
    diskNum: Word;
    cdDisk: Word;
    entriesThisDisk: Word;
    totalEntries: Word;
    cdSize: LongWord;
    cdOffset: LongWord;
    commentLen: Word;
  end;

function RawInflate(src: Pointer; srcLen: Integer; dst: Pointer; dstLen: Integer): Boolean;
var
  strm: z_stream;
  err: Integer;
begin
  if dstLen <= 0 then
  begin
    Result := True;
    Exit;
  end;
  FillChar(strm, SizeOf(strm), 0);
  strm.next_in := PByte(src);
  strm.avail_in := srcLen;
  strm.next_out := PByte(dst);
  strm.avail_out := dstLen;
  err := inflateInit2(strm, -MAX_WBITS);
  if err <> Z_OK then
  begin
    Result := False;
    Exit;
  end;
  err := inflate(strm, Z_FINISH);
  inflateEnd(strm);
  Result := ((err = Z_STREAM_END) or (err = Z_OK)) and (strm.avail_out = 0);
end;

procedure WipeDir(const dir: String);
var
  sr: TSearchRec;
  full: String;
begin
  if FindFirst(dir + '/*', faAnyFile, sr) = 0 then
  begin
    repeat
      if (sr.Name <> '.') and (sr.Name <> '..') then
      begin
        full := dir + '/' + sr.Name;
        if (sr.Attr and faDirectory) <> 0 then
          WipeDir(full)
        else
          SysUtils.DeleteFile(full);
      end;
    until FindNext(sr) <> 0;
    FindClose(sr);
  end;
  SysUtils.RemoveDir(dir);
end;

function ReadMarker(const markerPath: String; out size: Int64): Boolean;
var
  h: Integer;
  buf: array[0..63] of Char;
  n: Integer;
begin
  Result := False;
  size := -1;
  h := FileOpen(markerPath, fmOpenRead);
  if h = -1 then Exit;
  FillChar(buf, SizeOf(buf), 0);
  n := FileRead(h, buf, SizeOf(buf) - 1);
  FileClose(h);
  if n <= 0 then Exit;
  size := StrToInt64Def(Trim(String(buf)), -1);
  Result := size >= 0;
end;

procedure WriteMarker(const markerPath: String; size: Int64);
var
  h: Integer;
  s: AnsiString;
begin
  h := FileCreate(markerPath);
  if h = -1 then Exit;
  s := IntToStr(size);
  if Length(s) > 0 then
    FileWrite(h, s[1], Length(s));
  FileClose(h);
end;

function PK4_ExtractToDir(pk4Path: PChar; destDir: PChar): Boolean;
var
  zipHandle: Integer;
  zipSize: Int64;
  cachedSize: Int64;
  scanSize: Int64;
  scanBuf: array of Byte;
  i: Integer;
  eocdPos: Integer;
  eocd: TEOCDRecord;
  cdPos: Int64;
  cdEntryCount: Integer;
  entryIdx: Integer;
  cdh: TCentralDirHeader;
  nameBuf: array[0..1023] of Char;
  destPath: String;
  lfh: TLocalFileHeader;
  dataOffset: Int64;
  compBuf: Pointer;
  uncompBuf: Pointer;
  outHandle: Integer;
  markerPath: String;
  extractedCount: Integer;
  nameLen: Integer;
begin
  Result := False;

  zipHandle := FileOpen(pk4Path, fmOpenRead or fmShareDenyNone);
  if zipHandle = -1 then Exit;

  zipSize := FileSeek(zipHandle, Int64(0), 2);

  markerPath := String(destDir) + '/.pk4size';
  if ReadMarker(markerPath, cachedSize) and (cachedSize = zipSize) then
  begin
    FileClose(zipHandle);
    Result := True;
    Exit;
  end;

  // Locate the End Of Central Directory record by scanning backward from EOF.
  scanSize := zipSize;
  if scanSize > EOCD_SCAN_MAX then scanSize := EOCD_SCAN_MAX;
  if scanSize < 22 then
  begin
    Com_Printf('%s: too small to be a valid pk4/zip archive'#10, [pk4Path]);
    FileClose(zipHandle);
    Exit;
  end;
  SetLength(scanBuf, scanSize);
  FileSeek(zipHandle, zipSize - scanSize, 0);
  FileRead(zipHandle, scanBuf[0], scanSize);

  eocdPos := -1;
  for i := Integer(scanSize) - 22 downto 0 do
  begin
    if (scanBuf[i] = $50) and (scanBuf[i + 1] = $4b) and
       (scanBuf[i + 2] = $05) and (scanBuf[i + 3] = $06) then
    begin
      eocdPos := i;
      Break;
    end;
  end;

  if eocdPos = -1 then
  begin
    Com_Printf('%s: not a valid pk4/zip archive (no end-of-central-directory record)'#10, [pk4Path]);
    FileClose(zipHandle);
    Exit;
  end;

  Move(scanBuf[eocdPos], eocd, SizeOf(eocd));
  SetLength(scanBuf, 0);

  cdPos := eocd.cdOffset;
  cdEntryCount := eocd.totalEntries;

  WipeDir(String(destDir));
  ForceDirectories(String(destDir));

  extractedCount := 0;
  for entryIdx := 0 to cdEntryCount - 1 do
  begin
    FileSeek(zipHandle, cdPos, 0);
    FileRead(zipHandle, cdh, SizeOf(cdh));
    if cdh.signature <> CDFH_SIG then
    begin
      Com_Printf('%s: corrupt central directory'#10, [pk4Path]);
      FileClose(zipHandle);
      Exit;
    end;

    nameLen := cdh.nameLen;
    if nameLen > SizeOf(nameBuf) - 1 then
      nameLen := SizeOf(nameBuf) - 1;
    FillChar(nameBuf, SizeOf(nameBuf), 0);
    FileRead(zipHandle, nameBuf, nameLen);

    // advance to the next central-directory entry regardless of where we
    // wander below while extracting this one's data
    cdPos := cdPos + SizeOf(cdh) + cdh.nameLen + cdh.extraLen + cdh.commentLen;

    if nameLen > 0 then
    begin
      for i := 0 to nameLen - 1 do
        if nameBuf[i] = '\' then nameBuf[i] := '/';
    end;

    // skip directory entries
    if (nameLen = 0) or (nameBuf[nameLen - 1] = '/') then
      Continue;

    destPath := String(destDir) + '/' + String(nameBuf);
    ForceDirectories(ExtractFilePath(destPath));

    FileSeek(zipHandle, cdh.localHeaderOffset, 0);
    FileRead(zipHandle, lfh, SizeOf(lfh));
    if lfh.signature <> LFH_SIG then
    begin
      Com_Printf('%s: corrupt local header for %s'#10, [pk4Path, nameBuf]);
      Continue;
    end;
    dataOffset := Int64(cdh.localHeaderOffset) + SizeOf(lfh) + lfh.nameLen + lfh.extraLen;
    FileSeek(zipHandle, dataOffset, 0);

    outHandle := FileCreate(destPath);
    if outHandle = -1 then
    begin
      Com_Printf('%s: couldn''t create %s'#10, [pk4Path, destPath]);
      Continue;
    end;

    case cdh.method of
      METHOD_STORED:
        begin
          if cdh.compressedSize > 0 then
          begin
            GetMem(compBuf, cdh.compressedSize);
            FileRead(zipHandle, compBuf^, cdh.compressedSize);
            FileWrite(outHandle, compBuf^, cdh.compressedSize);
            FreeMem(compBuf);
          end;
          Inc(extractedCount);
        end;
      METHOD_DEFLATE:
        begin
          if cdh.uncompressedSize > 0 then
          begin
            GetMem(compBuf, cdh.compressedSize);
            FileRead(zipHandle, compBuf^, cdh.compressedSize);
            GetMem(uncompBuf, cdh.uncompressedSize);
            if RawInflate(compBuf, cdh.compressedSize, uncompBuf, cdh.uncompressedSize) then
              FileWrite(outHandle, uncompBuf^, cdh.uncompressedSize)
            else
              Com_Printf('%s: failed to decompress %s'#10, [pk4Path, nameBuf]);
            FreeMem(uncompBuf);
            FreeMem(compBuf);
          end;
          Inc(extractedCount);
        end;
    else
      Com_Printf('%s: %s uses unsupported compression method %d, skipped'#10,
        [pk4Path, nameBuf, Integer(cdh.method)]);
    end;

    FileClose(outHandle);
  end;

  FileClose(zipHandle);
  WriteMarker(markerPath, zipSize);

  Com_Printf('Added pk4 %s (%d files)'#10, [pk4Path, extractedCount]);
  Result := True;
end;

end.
