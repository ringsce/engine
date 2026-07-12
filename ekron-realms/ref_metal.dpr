library ref_metal;

{$IFDEF FPC}
  {$MODE Delphi}
{$ENDIF}

uses
  SysUtils,
  // explicit paths to avoid picking up stale same-named .ppu files that
  // happen to sit on the SDL2 unit search path (see realms.dpr/ref_soft.dpr)
  qfiles in 'game/qcommon/qfiles.pas',
  CPas in 'game/qcommon/CPas.pas',
  q_shared_add in 'game/q_shared_add.pas',
  gl_rmain in 'game/ref_metal/gl_rmain.pas';

exports
  GetRefAPI;

begin
end.
