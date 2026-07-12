library ref_soft;

{$IFDEF FPC}
  {$MODE Delphi}
{$ENDIF}

uses
  SysUtils,
  // explicit paths to avoid picking up stale same-named .ppu files that
  // happen to sit on the SDL2 unit search path (see realms.dpr - this
  // mirrors its convention for these specific units)
  qfiles in 'game/qcommon/qfiles.pas',
  CPas in 'game/qcommon/CPas.pas',
  q_shared_add in 'game/q_shared_add.pas',
  r_main in 'game/ref_soft/r_main.pas',
  {$IFDEF DARWIN}
  rw_imp in 'sys/mac/rw_imp.pas'
  {$ENDIF}
  {$IFDEF LINUX}
  rw_imp in 'sys/linux/rw_imp.pas'
  {$ENDIF}
  {$IFDEF MSWINDOWS}
  rw_imp in 'sys/win/rw_imp.pas'
  {$ENDIF}
  ;

exports
  GetRefAPI;

begin
end.
