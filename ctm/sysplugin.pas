unit sysPlugin;

{ sysPlugin - the "sys" plugin for the engine.

  Provides basic console I/O, string formatting and file operations.
  This is a rewrite of the original sysplugin.pas as a structurally
  valid Free Pascal unit: interface (declarations only) -> implementation
  (bodies) -> initialization -> end.  No C syntax. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils;

const
  PLUGIN_NAME = 'sys';
  ReadMaxLen  = 1024;     { kept for compatibility with the engine }
  FmtMaxLen   = 20000;    { kept for compatibility with the engine }

var
  ExitFlag: Boolean = False;  { set True by SysExit }
  ErrMsg:   string  = '';     { last error text; '' after a successful call }

{ --- plugin metadata --- }
function  GetPluginName: string;

{ --- console I/O --- }
procedure SysPrint(const S: string);              { write, no newline }
procedure SysPrintln(const S: string);            { write + newline }
function  SysReadln: string;                      { read one line from stdin }

{ --- formatting --- }
function  SysFmt(const FormatStr: string;
                 const Args: array of const): string;

{ --- file operations: all set ErrMsg and return False on failure --- }
function  SysCopyFile(const Source, Dest: string): Boolean;
function  SysMoveFile(const Source, Dest: string): Boolean;
function  SysDeleteFile(const FileName: string): Boolean;
function  SysRenameFile(const OldName, NewName: string): Boolean;
function  SysCreateTempFile(out FileName: string): Boolean;

{ --- control --- }
procedure SysExit;

implementation

function GetPluginName: string;
begin
  Result := PLUGIN_NAME;
end;

procedure SysPrint(const S: string);
begin
  Write(S);
end;

procedure SysPrintln(const S: string);
begin
  WriteLn(S);
end;

function SysReadln: string;
begin
  Result := '';
  if not EOF(Input) then
    ReadLn(Result);
end;

function SysFmt(const FormatStr: string;
  const Args: array of const): string;
begin
  { Format is the standard SysUtils routine. "array of const" is the
    real Object Pascal variadic form - not C-style "..." . }
  Result := Format(FormatStr, Args);
end;

function SysCopyFile(const Source, Dest: string): Boolean;
var
  Src, Dst: TFileStream;
begin
  Result := False;
  ErrMsg := '';
  try
    Src := TFileStream.Create(Source, fmOpenRead or fmShareDenyWrite);
    try
      Dst := TFileStream.Create(Dest, fmCreate);
      try
        Dst.CopyFrom(Src, 0);   { 0 = copy the entire source stream }
        Result := True;
      finally
        Dst.Free;
      end;
    finally
      Src.Free;
    end;
  except
    on E: Exception do
      ErrMsg := E.Message;
  end;
end;

function SysDeleteFile(const FileName: string): Boolean;
begin
  ErrMsg := '';
  Result := DeleteFile(FileName);
  if not Result then
    ErrMsg := 'Could not delete ' + FileName;
end;

function SysMoveFile(const Source, Dest: string): Boolean;
begin
  ErrMsg := '';
  { A plain rename only works within one filesystem; if it fails,
    fall back to copy-then-delete. }
  Result := RenameFile(Source, Dest);
  if Result then
    Exit;
  if SysCopyFile(Source, Dest) then
    Result := SysDeleteFile(Source);
end;

function SysRenameFile(const OldName, NewName: string): Boolean;
begin
  ErrMsg := '';
  Result := RenameFile(OldName, NewName);
  if not Result then
    ErrMsg := 'Could not rename ' + OldName;
end;

function SysCreateTempFile(out FileName: string): Boolean;
var
  F: TFileStream;
begin
  Result := False;
  ErrMsg := '';
  FileName := GetTempFileName;
  try
    F := TFileStream.Create(FileName, fmCreate);
    F.Free;
    Result := True;
  except
    on E: Exception do
      ErrMsg := E.Message;
  end;
end;

procedure SysExit;
begin
  ExitFlag := True;
end;

initialization
  ExitFlag := False;
  ErrMsg   := '';

end.
