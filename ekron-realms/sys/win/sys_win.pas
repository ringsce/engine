unit sys_win;

{$mode objfpc}{$H+}

interface

uses
  q_shared, Common, Windows;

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

procedure WinMain_Run;

implementation

uses
  SysUtils, q_shwin;

var
  hInst:       THandle;
  console_buf: array[0..255] of Char;

procedure Sys_Init;
begin
  hInst := GetModuleHandle(nil);
  AllocConsole;
  SetConsoleTitle('Ekron Realms');
end;

procedure Sys_Error(error: PChar; args: array of const);
begin
  WriteLn(ErrOutput, 'ERROR: ' + Format(AnsiString(error), args));
  MessageBox(0, PChar('ERROR: ' + Format(AnsiString(error), args)), 'Error', MB_OK or MB_ICONERROR);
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
  n: DWORD;
begin
  Result := nil;
  if ReadConsole(GetStdHandle(STD_INPUT_HANDLE), @console_buf[0], SizeOf(console_buf) - 1, n, nil) then
  begin
    if n > 0 then
    begin
      console_buf[n] := #0;
      Result := @console_buf[0];
    end;
  end;
end;

procedure Sys_AppActivate;  begin end;
procedure Sys_UnloadGame;   begin end;
procedure Sys_SendKeyEvents; begin end;

function Sys_GetGameAPI(parms: Pointer): Pointer;
begin
  Result := nil;
end;

function Sys_GetClipboardData: PChar;
begin
  Result := nil;
end;

procedure WinMain_Run;
var
  oldtime, newtime, time: Integer;
  argv: TComArgvArray;
begin
  Sys_Init;
  argv[0] := PChar(ParamStr(0));
  Qcommon_Init(1, @argv);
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
