unit q_shlinux;

{$mode objfpc}{$H+}

interface

uses
  q_shared;

function Sys_Milliseconds: Integer;
procedure Sys_Mkdir(path: PChar);
function Sys_FindFirst(path: PChar; musthave, canthave: Cardinal): PChar;
function Sys_FindNext(musthave, canthave: Cardinal): PChar;
procedure Sys_FindClose;
function htons(hostshort: Word): Word;
function ntohs(netshort: Word): Word;
function htonl(hostlong: LongWord): LongWord;
function ntohl(netlong: LongWord): LongWord;

implementation

uses
  SysUtils;

var
  findbase: AnsiString;
  findpath: AnsiString;
  findsearch: TSearchRec;
  findactive: Boolean = False;
  msec_base: QWord;
  msec_initialized: Boolean = False;

function Sys_Milliseconds: Integer;
begin
  if not msec_initialized then
  begin
    msec_base := SysUtils.GetTickCount64;
    msec_initialized := True;
  end;
  Result := Integer(SysUtils.GetTickCount64 - msec_base);
end;

function CompareAttributes(found: LongInt; musthave, canthave: Cardinal): qboolean;
{$PUSH}{$WARN SYMBOL_PLATFORM OFF}
begin
  Result := False;
  if (((found and faReadOnly)  <> 0) and ((canthave and SFF_RDONLY) <> 0)) then Exit;
  if (((found and faHidden)    <> 0) and ((canthave and SFF_HIDDEN) <> 0)) then Exit;
  if (((found and faSysFile)   <> 0) and ((canthave and SFF_SYSTEM) <> 0)) then Exit;
  if (((found and faDirectory) <> 0) and ((canthave and SFF_SUBDIR) <> 0)) then Exit;
  if (((found and faArchive)   <> 0) and ((canthave and SFF_ARCH)   <> 0)) then Exit;
  if (((found and faReadOnly)  = 0)  and ((musthave and SFF_RDONLY) <> 0)) then Exit;
  if (((found and faHidden)    = 0)  and ((musthave and SFF_HIDDEN) <> 0)) then Exit;
  if (((found and faSysFile)   = 0)  and ((musthave and SFF_SYSTEM) <> 0)) then Exit;
  if (((found and faDirectory) = 0)  and ((musthave and SFF_SUBDIR) <> 0)) then Exit;
  if (((found and faArchive)   = 0)  and ((musthave and SFF_ARCH)   <> 0)) then Exit;
  Result := True;
end;
{$POP}

procedure Sys_Mkdir(path: PChar);
begin
  SysUtils.CreateDir(path);
end;

function Sys_FindFirst(path: PChar; musthave, canthave: Cardinal): PChar;
begin
  Result := nil;
  if findactive then Sys_FindClose;
  findbase := ExtractFilePath(AnsiString(path));
  if SysUtils.FindFirst(AnsiString(path), faAnyFile, findsearch) = 0 then
  begin
    findactive := True;
    while not CompareAttributes(findsearch.Attr, musthave, canthave) do
    begin
      if SysUtils.FindNext(findsearch) <> 0 then begin Sys_FindClose; Exit; end;
    end;
    findpath := findbase + findsearch.Name;
    Result := PChar(findpath);
  end;
end;

function Sys_FindNext(musthave, canthave: Cardinal): PChar;
begin
  Result := nil;
  if not findactive then Exit;
  while SysUtils.FindNext(findsearch) = 0 do
  begin
    if CompareAttributes(findsearch.Attr, musthave, canthave) then
    begin
      findpath := findbase + findsearch.Name;
      Result := PChar(findpath);
      Exit;
    end;
  end;
  Sys_FindClose;
end;

procedure Sys_FindClose;
begin
  if findactive then begin SysUtils.FindClose(findsearch); findactive := False; end;
end;

function htons(hostshort: Word): Word;
begin
  Result := ((hostshort and $FF) shl 8) or (hostshort shr 8);
end;

function ntohs(netshort: Word): Word;
begin
  Result := htons(netshort);
end;

function htonl(hostlong: LongWord): LongWord;
begin
  Result := ((hostlong and $FF) shl 24) or
            (((hostlong shr 8) and $FF) shl 16) or
            (((hostlong shr 16) and $FF) shl 8) or
            ((hostlong shr 24) and $FF);
end;

function ntohl(netlong: LongWord): LongWord;
begin
  Result := htonl(netlong);
end;

end.
