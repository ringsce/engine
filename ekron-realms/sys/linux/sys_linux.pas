unit sys_linux;

{$mode objfpc}{$H+}

interface

uses
  q_shared, Common;

var
  sys_frame_time: Cardinal;

procedure Sys_Init;
procedure Sys_Error(error: PChar; args: array of const);
procedure Sys_Quit;
procedure Sys_ConsoleOutput(aString: PChar);
function  Sys_ConsoleInput: PChar;
procedure Sys_AppActivate;
procedure Sys_UnloadGame;
function  Sys_GetGameAPI(parms: Pointer): Pointer;
function  Sys_GetClipboardData: PChar;
procedure Sys_SendKeyEvents;

procedure Main(argc: Integer; argv: PChar);

implementation

uses
  SysUtils, BaseUnix, q_shlinux;

var
  console_buf: array[0..255] of Char;
  con_end:     Integer = 0;

procedure Sys_Init;
begin
end;

procedure Sys_Error(error: PChar; args: array of const);
begin
  WriteLn(ErrOutput, 'ERROR: ' + Format(AnsiString(error), args));
  Halt(1);
end;

procedure Sys_Quit;
begin
  Halt(0);
end;

procedure Sys_ConsoleOutput(aString: PChar);
begin
  Write(aString);
end;

function Sys_ConsoleInput: PChar;
var
  n: cint;
begin
  Result := nil;
  // non-blocking check: try to read without blocking using select
  n := fpread(0, console_buf[con_end], SizeOf(console_buf) - 1 - con_end);
  if n > 0 then
  begin
    Inc(con_end, n);
    console_buf[con_end] := #0;
    Result := @console_buf[0];
    con_end := 0;
  end;
end;

procedure Sys_AppActivate;
begin
end;

procedure Sys_UnloadGame;
begin
end;

function Sys_GetGameAPI(parms: Pointer): Pointer;
begin
  Result := nil;
end;

function Sys_GetClipboardData: PChar;
begin
  Result := nil;
end;

procedure Sys_SendKeyEvents;
begin
end;

procedure Main(argc: Integer; argv: PChar);
var
  args:     TComArgvArray;
  i:        Integer;
  oldtime, newtime, time: Integer;
begin
  FillChar(args, SizeOf(args), 0);
  args[0] := argv;
  for i := 1 to argc - 1 do
    args[i] := PChar(ParamStr(i));
  Qcommon_Init(argc, @args);
  oldtime := Sys_Milliseconds;
  while True do
  begin
    newtime := Sys_Milliseconds;
    time := newtime - oldtime;
    if time > 0 then
    begin
      Qcommon_Frame(time);
      oldtime := newtime;
    end;
  end;
end;

end.
