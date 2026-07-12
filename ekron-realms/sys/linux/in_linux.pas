unit in_linux;

{$mode objfpc}{$H+}

interface

uses
  q_shared, cvar;

var
  in_mouse:    cvar_p;
  in_joystick: cvar_p;

procedure IN_Init;
procedure IN_Shutdown;
procedure IN_Commands;
procedure IN_Move(cmd: usercmd_p);
procedure IN_Frame;
procedure IN_Activate(active: qboolean);

implementation

procedure IN_Init;
begin
  in_mouse    := Cvar_Get('in_mouse',    '1', CVAR_ARCHIVE);
  in_joystick := Cvar_Get('in_joystick', '0', CVAR_ARCHIVE);
end;

procedure IN_Shutdown;   begin end;
procedure IN_Commands;   begin end;
procedure IN_Move(cmd: usercmd_p); begin end;
procedure IN_Frame;      begin end;
procedure IN_Activate(active: qboolean); begin end;

end.
