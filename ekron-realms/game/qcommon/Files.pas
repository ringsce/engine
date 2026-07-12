unit Files;

{$IFDEF FPC}
  {$MODE Delphi}
{$ENDIF}

interface

uses
  SysUtils,
  q_Shared,
  qfiles,
  Cmd,
  Common,
  {$IFDEF LINUX}
  BaseUnix, Unix, UnixType,
  {$ENDIF}
  CVar;

// Declare all functions and procedures here

procedure FS_InitFilesystem; cdecl;
procedure FS_SetGamedir(dir: PChar); cdecl;
function FS_Gamedir: PChar; cdecl;
function FS_NextPath(prevpath: PChar): PChar; cdecl;
procedure FS_ExecAutoexec; cdecl;

function FS_FOpenFile(filename: PChar; var file_: Integer): Integer; cdecl;
procedure FS_FCloseFile(var file_: Integer); cdecl;

function FS_LoadFile(path: PChar; buffer: PPointer): Integer; cdecl;
procedure FS_Read(buffer: Pointer; len: Integer; var file_: Integer); cdecl;
procedure FS_FreeFile(buffer: Pointer); cdecl;
procedure FS_CreatePath(path: PChar); cdecl;

function Developer_searchpath(who: Integer): Integer; cdecl;
function FS_ListFiles(findname: PChar; var numfiles: Integer; musthave, canthave: Cardinal): PPCharArray; cdecl;

var
  fs_gamedirvar: cvar_p;
  file_from_pak: Integer;

implementation

uses // THIS IS THE CORRECT PLACE FOR IMPLEMENTATION-SPECIFIC USES
  {$IFDEF MSWINDOWS}
  sys_win, q_shwin,
  {$ENDIF}

  {$IFDEF LINUX}
  sys_linux, q_shlinux,
  {$ENDIF}

  {$IFDEF DARWIN}
  sys_mac, q_shmac, // Use macOS-specific system handling
  {$ENDIF}

  (*{$IFDEF FPC}
  q_shlinux, // FPC-specific shared library handling for Linux/macOS
  {$ENDIF}*)

  Pk4,
  CPas;

  (*
  =============================================================================

  QUAKE FILESYSTEM

  =============================================================================
  *)

type
  filelink_p = ^filelink_t;
  filelink_t = record
    next: filelink_p;
    from: PChar;
    fromlength: Integer;
    to_: PChar;
  end;
  //filelink_t = filelink_s;

var
  fs_links: filelink_p;
  fs_gamedir_: array[0..MAX_OSPATH - 1] of Char;
  fs_basedir: cvar_p;
  fs_cddir: cvar_p;


type
  searchpath_p = ^searchpath_t;
  searchpath_t = record
    filename: array[0..MAX_OSPATH - 1] of Char;
    next: searchpath_p;
  end;
  //searchpath_t = searchpath_s;

var
  fs_searchpaths: searchpath_p;
  fs_base_searchpaths: searchpath_p;    // without gamedirs

  (*

  All of Quake's data access is through a hierchal file system, but the contents of the file system can be transparently merged from several sources.

  The "base directory" is the path to the directory holding the quake.exe and all game directories.  The sys_* files pass this to host_init in quakeparms_t->basedir.  This can be overridden with the "-basedir" command line parm to allow code debugging in a different directory.  The base directory is
  only used during filesystem initialization.

  The "game directory" is the first tree on the search path and directory that all generated files (savegames, screenshots, demos, config files) will be saved to.  This can be overridden with the "-game" command line parameter.  The game directory can never be changed while quake is executing.  This is a precacution against having a malicious server instruct clients to write files over areas they shouldn't.

  *)

  (*
  ================
  FS_filelength
  ================
  *)

function FS_filelength(file_: Integer): Integer;
var
  CurPos: Integer;
begin
  { Get current position }
  CurPos := FileSeek(file_, 0, 1);
  { Seek to end }
  Result := FileSeek(file_, 0, 2);
  { And restore original position }
  FileSeek(file_, CurPos, 0);
end;

(*
============
FS_CreatePath

Creates any directories needed to store the given filename
============
*)

procedure FS_CreatePath(path: PChar);
var
  ofs: PChar;
begin
  // for (ofs = path+1 ; *ofs ; ofs++)
  ofs := path + 1;
  while (ofs^ <> #0) do
  begin
    if (ofs^ = '/') then
    begin                           // create the directory
      ofs^ := #0;
      Sys_Mkdir(path);
      ofs^ := '/';
    end;
    Inc(ofs)
  end;
end;

(*
==============
FS_FCloseFile

For some reason, other dll's can't just cal fclose()
on files returned by FS_FOpenFile...
==============
*)

procedure FS_FCloseFile(var file_: integer);
begin
  FileClose(file_);
  file_ := 0;
end;

// RAFAEL
(*
  Developer_searchpath
*)

function Developer_searchpath(who: Integer): Integer;
var
  //  ch: Integer;
    // PMM - warning removal
  //	char	*start;
  search: searchpath_p;
begin
  {//Clootie: code below was not used anyway
    if (who = 1) then // xatrix
      ch := 'x'
    else if (who = 2)
      ch := 'r';
  }

    // for (search = fs_searchpaths ; search ; search = search->next)
  search := fs_searchpaths;
  while (search <> nil) do
  begin
    // You will still likely get an error here regarding StrPos returning Integer vs PChar
    // I'm not changing it yet, as the main error was the USES placement.
    // This part needs to be fixed to `StrPos(search.filename, 'xatrix') > 0`
    if (StrPos(search.filename, 'xatrix') <> nil) then
    begin
      Result := 1;
      Exit;
    end;

    // Same here, `StrPos(search.filename, 'rogue') > 0`
    if (StrPos(search.filename, 'rogue') <> nil) then
    begin
      Result := 2;
      Exit;
    end;
    //Clootie: Code below was originally commented
    (*
      start = strchr (search->filename, ch);

      if (start == NULL)
        continue;

      if (strcmp (start ,"xatrix") == 0)
        return (1);
    *)
    search := search.next;
  end;
  Result := 0;
end;

(*
===========
FS_FOpenFile

Finds the file in the search path.
returns filesize and an open FILE *
Used for streaming data out of either a pak file or
a seperate file.
===========
*)

// Build dest = a + sep + b without Com_sprintf (avoids FPC aarch64 open-array bug).
procedure JoinPath(dest: PChar; maxLen: Integer; a, sep, b: PChar);
var n: Integer;
begin
  StrLCopy(dest, a, maxLen - 1);
  n := StrLen(dest);
  if (sep <> nil) and (n < maxLen - 1) then
  begin
    StrLCopy(dest + n, sep, maxLen - 1 - n);
    n := StrLen(dest);
  end;
  if n < maxLen - 1 then
    StrLCopy(dest + n, b, maxLen - 1 - n);
end;

function FS_FOpenFile(filename: PChar; var file_: integer): Integer;
var
  search: searchpath_p;
  netpath: array[0..MAX_OSPATH - 1] of Char;
  link: filelink_p;
begin
  file_from_pak := 0;

  // check for links first
  link := fs_links;
  while (link <> nil) do
  begin
    if (strncmp(filename, link.from, link.fromlength) = 0) then
    begin
      // netpath = link.to_ + (filename + link.fromlength)
      JoinPath(netpath, SizeOf(netpath), link.to_, nil, filename + link.fromlength);
      file_ := FileOpen(netpath, fmOpenRead);
      if (file_ <> -1) then
      begin
        Com_DPrintf('link file: %s'#10, [netpath]);
        Result := FS_filelength(file_);
        Exit;
      end;
      file_ := 0;
      Result := -1;
      Exit;
    end;
    link := link.next;
  end;

  // search through the path, one element at a time
  // (pk4 archives are pre-extracted to a scratch directory by
  // FS_AddGameDirectory, so every search path entry is a plain directory)
  search := fs_searchpaths;
  while (search <> nil) do
  begin
    JoinPath(netpath, SizeOf(netpath), PChar(@search.filename[0]), '/', filename);
    file_ := FileOpen(netpath, fmOpenRead);
    if (file_ <> -1) then
    begin
      Com_DPrintf('FindFile: %s'#10, [netpath]);
      Result := FS_filelength(file_);
      Exit;
    end;

    search := search.next;
  end;

  Com_DPrintf('FindFile: can''t find %s'#10, [filename]);
  file_ := 0;
  Result := -1;
end;

(*
=================
FS_ReadFile

Properly handles partial reads
=================
*)
const
  MAX_READ = $10000;            // read in blocks of 64k

procedure FS_Read(buffer: Pointer; len: Integer; var file_: integer);
var
  block, remaining: Integer;
  read: Integer;
  buf: PByte;
  tries: Integer;
begin
  buf := PByte(buffer);

  // read in chunks for progress bar
  remaining := len;
  tries := 0;
  while (remaining <> 0) do
  begin
    block := remaining;
    if (block > MAX_READ) then
      block := MAX_READ;
    read := FileRead(file_, buf^, block);
    if (read = 0) then
    begin
      if (tries = 0) then
        tries := 1
      else
        Com_Error(ERR_FATAL, 'FS_Read: 0 bytes read', []);
    end;

    if (read = -1) then
      Com_Error(ERR_FATAL, 'FS_Read: -1 bytes read', []);
    if (read <> block) then
      Com_Error(ERR_FATAL, 'FS_Read: read less when requested', []);

    // do some progress bar thing here...

    remaining := remaining - read;
    Inc(buf, read);
  end;
end;

(*
============
FS_LoadFile

Filename are reletive to the quake search path
a null buffer will just return the file length without loading
============
*)

function FS_LoadFile(path: PChar; buffer: PPointer): Integer;
var
  h: integer;
  buf: PByte;
  len: Integer;
begin
  //buf := nil;	// quiet compiler warning //Clootie: not needed in Delphi

// look for it in the filesystem or pack files
  len := FS_FOpenFile(path, h);
  if (len = -1) then             // (!h)
  begin
    if (buffer <> nil) then
      buffer^ := nil;
    Result := -1;
    Exit;
  end;

  if (buffer = nil) then
  begin
    FileClose(h);
    Result := len;
    Exit;
  end;

  buf := Z_Malloc(len);
  buffer^ := buf;

  FS_Read(buf, len, h);

  FileClose(h);

  Result := len;
end;

(*
=============
FS_FreeFile
=============
*)

procedure FS_FreeFile(buffer: Pointer);
begin
  Z_Free(buffer);
end;

(*
================
FS_AddGameDirectory

Sets fs_gamedir_, adds the directory to the head of the path,
then extracts and adds pak0.pk4 pak1.pk4 ... pak9.pk4

pk4 files are standard ZIP archives (stored or deflated entries), so they
can be authored with any compliant zip tool. Each one is extracted once
to a sibling "<name>.pk4dir" scratch directory, which is then added to the
search path like an ordinary game directory - re-extraction is skipped on
later runs as long as the pk4's size hasn't changed.
================
*)

procedure FS_AddGameDirectory(dir: PChar);
var
  i: Integer;
  search: searchpath_p;
  pakfile: array[0..MAX_OSPATH - 1] of Char;
  pakdir: array[0..MAX_OSPATH - 1] of Char;
  s: AnsiString;
begin
  if dir = nil then Exit;
  StrCopy(fs_gamedir_, dir);

  search := Z_Malloc(SizeOf(searchpath_t));
  StrCopy(search.filename, dir);
  search.next := fs_searchpaths;
  fs_searchpaths := search;

  for i := 0 to 9 do
  begin
    s := AnsiString(dir) + '/pak' + AnsiString(IntToStr(i)) + '.pk4';
    StrPLCopy(pakfile, s, SizeOf(pakfile) - 1);
    s := AnsiString(dir) + '/pak' + AnsiString(IntToStr(i)) + '.pk4dir';
    StrPLCopy(pakdir, s, SizeOf(pakdir) - 1);
    if not PK4_ExtractToDir(pakfile, pakdir) then
      Continue;
    search := Z_Malloc(SizeOf(searchpath_t));
    StrCopy(search.filename, pakdir);
    search.next := fs_searchpaths;
    fs_searchpaths := search;
  end;
end;

(*
============
FS_Gamedir

Called to find where to write a file (demos, savegames, etc)
============
*)

function FS_Gamedir: PChar;
begin
  if (fs_gamedir_ <> nil) then
    Result := fs_gamedir_
  else
    Result := BASEDIRNAME;
end;

(*
=============
FS_ExecAutoexec
=============
*)

procedure FS_ExecAutoexec; cdecl{$IFDEF DARWIN}; public name '_FS_ExecAutoexec'{$ELSE}; public name 'FS_ExecAutoexec'{$ENDIF};
var
  dir: PChar;
  name: array[0..MAX_QPATH - 1] of Char;
  s: AnsiString;
begin
  dir := Cvar_VariableString('gamedir');
  if (dir <> nil) and (dir[0] <> #0) then
    s := AnsiString(fs_basedir.string_) + '/' + AnsiString(dir) + '/autoexec.cfg'
  else
    s := AnsiString(fs_basedir.string_) + '/' + BASEDIRNAME + '/autoexec.cfg';
  StrPLCopy(name, s, SizeOf(name) - 1);
  if (Sys_FindFirst(name, 0, SFF_SUBDIR or SFF_HIDDEN or SFF_SYSTEM) <> nil) then
    Cbuf_AddText('exec autoexec.cfg'#10);
  Sys_FindClose;
end;

(*
================
FS_SetGamedir

Sets the gamedir and path to a different directory.
================
*)

procedure FS_SetGamedir(dir: PChar); cdecl{$IFDEF DARWIN}; public name '_FS_SetGamedir'{$ELSE}; public name 'FS_SetGamedir'{$ENDIF};
var
  next: searchpath_p;
begin
  if (strstr(dir, '..') <> nil) or (strstr(dir, '/') <> nil) or
    (strstr(dir, '\') <> nil) or (strstr(dir, ':') <> nil) then
  begin
    Com_Printf('Gamedir should be a single filename, not a path'#10, []);
    Exit;
  end;

  //
  // free up any current game dir info
  //
  while (fs_searchpaths <> fs_base_searchpaths) do
  begin
    next := fs_searchpaths.next;
    Z_Free(fs_searchpaths);
    fs_searchpaths := next;
  end;

  //
  // flush all data, so it will be forced to reload
  //
  if (dedicated <> nil) and (dedicated.value = 0) then
    Cbuf_AddText('vid_restart'#10'snd_restart'#10);

  JoinPath(fs_gamedir_, SizeOf(fs_gamedir_), fs_basedir.string_, '/', dir);

  if (strcmp(dir, BASEDIRNAME) = 0) or (dir^ = #0) then
  begin
    Cvar_FullSet('gamedir', '', CVAR_SERVERINFO or CVAR_NOSET);
    Cvar_FullSet('game', '', CVAR_LATCH or CVAR_SERVERINFO);
  end
  else
  begin
    Cvar_FullSet('gamedir', dir, CVAR_SERVERINFO or CVAR_NOSET);
    if (fs_cddir.string_[0] <> #0) then
      FS_AddGameDirectory(va('%s/%s', [fs_cddir.string_, dir]));
    FS_AddGameDirectory(va('%s/%s', [fs_basedir.string_, dir]));
  end;
end;

(*
================
FS_Link_f

Creates a filelink_t
================
*)

procedure FS_Link_f; cdecl;
var
  l: filelink_p;
  prev: ^filelink_p;
begin
  if (Cmd_Argc <> 3) then
  begin
    Com_Printf('USAGE: link <from> <to>'#10, []);
    Exit;
  end;

  // see if the link already exists
  prev := @fs_links;
  // for (l=fs_links ; l ; l=l->next)
  l := fs_links;
  while (l <> nil) do
  begin
    if (strcmp(l.from, Cmd_Argv(1)) = 0) then
    begin
      Z_Free(l.to_);
      if (StrLen(Cmd_Argv(2)) = 0) then
      begin                           // delete it
        prev^ := l.next;
        Z_Free(l.from);
        Z_Free(l);
        Exit;
      end;
      l.to_ := CopyString(Cmd_Argv(2));
      Exit;
    end;
    prev := @l.next;

    l := l.next;
  end;

  // create a new link
  l := Z_Malloc(SizeOf(l^));
  l.next := fs_links;
  fs_links := l;
  l.from := CopyString(Cmd_Argv(1));
  l.fromlength := StrLen(l.from);
  l.to_ := CopyString(Cmd_Argv(2));
end;

(*
** FS_ListFiles
*)

function FS_ListFiles(findname: PChar; var numfiles: Integer; musthave, canthave: Cardinal): PPCharArray;
var
  s: PChar;
  nfiles: Integer;
  list: PPCharArray;
begin
  nfiles := 0;
  //list := nil; //Clootie: not needed in Delphi

  s := Sys_FindFirst(findname, musthave, canthave);
  while (s <> nil) do
  begin
    if (s[strlen(s) - 1] <> '.') then
      Inc(nfiles);
    s := Sys_FindNext(musthave, canthave);
  end;
  Sys_FindClose;

  if (nfiles = 0) then
  begin
    Result := nil;
    Exit;
  end;

  Inc(nfiles);                           // add space for a guard
  numfiles := nfiles;

  GetMem(list, SizeOf(PChar) * nfiles);
  FillChar(list^, SizeOf(PChar) * nfiles, 0);

  s := Sys_FindFirst(findname, musthave, canthave);
  nfiles := 0;
  while (s <> nil) do
  begin
    if (s[strlen(s) - 1] <> '.') then
    begin
      list[nfiles] := StrNew(s);      // strdup(s)
{$IFDEF MSWINDOWS}
      StrLower(list[nfiles]);          // strlwr(list[nfiles]);
{$ENDIF}
      Inc(nfiles);
    end;
    s := Sys_FindNext(musthave, canthave);
  end;
  Sys_FindClose;

  Result := list;
end;

(*
** FS_Dir_f
*)

procedure FS_Dir_f; cdecl;
var
  path: PChar;
  findname: array[0..1023] of Char;
  wildcard: array[0..1023] of Char;
  dirnames: PPCharArray;
  ndirs: Integer;
  tmp: PChar;
  i: Integer;
begin
  path := nil;
  FillChar(findname, SizeOf(findname), #0);
  wildcard := '*.*';

  if (Cmd_Argc <> 1) then
  begin
    StrCopy(wildcard, Cmd_Argv(1));
  end;

  path := FS_NextPath(path);
  while (path <> nil) do
  begin
    tmp := findname;

    JoinPath(findname, SizeOf(findname), path, '/', wildcard);

    while (tmp^ <> #0) do
    begin
      if (tmp^ = '\') then
        tmp^ := '/';
      Inc(tmp);
    end;
    Com_Printf('Directory of %s'#10, [findname]);
    Com_Printf('----'#10, []);

    dirnames := FS_ListFiles(findname, ndirs, 0, 0);
    if (dirnames <> nil) then
    begin
      for i := 0 to ndirs - 2 do
      begin
        if (StrRScan(dirnames[i], '/') <> nil) then // strrchr( dirnames[i], '/' )
          Com_Printf('%s'#10, [PChar(StrRScan(dirnames[i], '/') + 1)])
        else
          Com_Printf('%s'#10, [dirnames[i]]);

        StrDispose(dirnames[i]);      // free(dirnames[i]);
      end;
      FreeMem(dirnames);           // free(dirnames);
    end;
    Com_Printf(#10, []);
    path := FS_NextPath(path)
  end;
end;

(*
============
FS_Path_f

============
*)

procedure FS_Path_f; cdecl;
var
  s: searchpath_p;
  l: filelink_p;
begin
  Com_Printf('Current search path:'#10, []);
  // for (s=fs_searchpaths ; s ; s=s->next)
  s := fs_searchpaths;
  while (s <> nil) do
  begin
    if (s = fs_base_searchpaths) then
      Com_Printf('----------'#10, []);
    Com_Printf('%s'#10, [s.filename]);
    s := s.next;
  end;

  Com_Printf(#10'Links:'#10, []);
  // for (l=fs_links ; l ; l=l->next)
  l := fs_links;
  while (l <> nil) do
  begin
    Com_Printf('%s : %s'#10, [l.from, l.to_]);
    l := l.next;
  end;
end;

(*
================
FS_NextPath

Allows enumerating all of the directories in the search path
================
*)

function FS_NextPath(prevpath: PChar): PChar;
var
  s: searchpath_p;
  prev: PChar;
begin
  if (prevpath = nil) then
  begin
    Result := fs_gamedir_;
    Exit;
  end;

  prev := fs_gamedir_;
  // for (s=fs_searchpaths ; s ; s=s->next)
  s := fs_searchpaths;
  while (s <> nil) do
  begin
    if (prevpath = prev) then
    begin
      Result := s.filename;
      Exit;
    end;
    prev := s.filename;
    s := s.next;
  end;

  Result := nil;
end;

(*
================
FS_InitFilesystem
================
*)

procedure FS_InitFilesystem;
begin
  Cmd_AddCommand('path', @FS_Path_f);
  Cmd_AddCommand('link', @FS_Link_f);
  Cmd_AddCommand('dir', @FS_Dir_f);

  fs_basedir := Cvar_Get('basedir', '.', CVAR_NOSET);

  fs_cddir := Cvar_Get('cddir', '', CVAR_NOSET);
  if (fs_cddir <> nil) and (fs_cddir.string_ <> nil) and (fs_cddir.string_[0] <> #0) then
    FS_AddGameDirectory(va('%s/' + BASEDIRNAME, [fs_cddir.string_]));

  FS_AddGameDirectory(va('%s/' + BASEDIRNAME, [fs_basedir.string_]));

  // any set gamedirs will be freed up to here
  fs_base_searchpaths := fs_searchpaths;

  // check for game override
  fs_gamedirvar := Cvar_Get('game', '', CVAR_LATCH or CVAR_SERVERINFO);
  if (fs_gamedirvar <> nil) and (fs_gamedirvar.string_ <> nil) and (fs_gamedirvar.string_[0] <> #0) then
    FS_SetGamedir(fs_gamedirvar.string_);
end;

end.
