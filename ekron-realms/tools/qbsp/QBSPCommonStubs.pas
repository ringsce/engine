{$ALIGN ON}{$MINENUMSIZE 4}
unit QBSPCommonStubs;

{$IFDEF FPC}
  {$MODE Delphi}
{$ENDIF}

// q_shared.pas calls Com_Printf on a couple of rare error paths we'll
// probably never hit, but it still has to link. The real Com_Printf lives
// in Common.pas, which drags in basically the whole client - not worth it
// for a console tool, so this is a tiny stand-in instead.

interface

uses
  SysUtils;

procedure Com_Printf(fmt: PChar; const args: array of const); overload;
procedure Com_Printf(fmt: PChar); overload;

implementation

procedure Com_Printf(fmt: PChar; const args: array of const); overload;
begin
  WriteLn(ErrOutput, 'qbsp: ', Format(string(fmt), args));
end;

procedure Com_Printf(fmt: PChar); overload;
begin
  WriteLn(ErrOutput, 'qbsp: ', string(fmt));
end;

end.
