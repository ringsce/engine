unit net_udp;

{$mode objfpc}{$H+}

interface

uses
  q_shared, Common;

procedure NET_Init;
procedure NET_Shutdown;
procedure NET_Config(multiplayer: qboolean);
function  NET_GetPacket(sock: netsrc_t; var net_from: netadr_t; var net_message: sizebuf_t): qboolean;
procedure NET_SendPacket(sock: netsrc_t; length: Integer; data: Pointer; const to_: netadr_t);
function  NET_StringToAdr(s: PChar; var a: netadr_t): qboolean;
function  NET_IsLocalAddress(const adr: netadr_t): qboolean;
function  NET_CompareBaseAdr(const a, b: netadr_t): qboolean;
function  NET_CompareAdr(const a, b: netadr_t): qboolean;
procedure NET_Sleep(msec: Integer);

implementation

uses
  SysUtils, Sockets, BaseUnix;

procedure NET_Init;
begin
end;

procedure NET_Shutdown;
begin
end;

procedure NET_Config(multiplayer: qboolean);
begin
end;

function NET_GetPacket(sock: netsrc_t; var net_from: netadr_t; var net_message: sizebuf_t): qboolean;
begin
  Result := False;
end;

procedure NET_SendPacket(sock: netsrc_t; length: Integer; data: Pointer; const to_: netadr_t);
begin
end;

function NET_StringToAdr(s: PChar; var a: netadr_t): qboolean;
var
  addr: in_addr;
  port: Integer;
  host: AnsiString;
  portStr: AnsiString;
  colon: Integer;
begin
  Result := False;
  FillChar(a, SizeOf(a), 0);
  if s = nil then Exit;

  host := AnsiString(s);
  port := 27910;

  colon := Pos(':', host);
  if colon > 0 then
  begin
    portStr := Copy(host, colon + 1, Length(host));
    host := Copy(host, 1, colon - 1);
    port := StrToIntDef(portStr, port);
  end;

  if host = 'localhost' then
    host := '127.0.0.1';

  addr := StrToNetAddr(host);
  if addr.s_addr = 0 then Exit;

  a.type_ := NA_IP;
  a.ip[0] := addr.s_bytes[1];
  a.ip[1] := addr.s_bytes[2];
  a.ip[2] := addr.s_bytes[3];
  a.ip[3] := addr.s_bytes[4];
  a.port  := htons(port);
  Result  := True;
end;

function NET_IsLocalAddress(const adr: netadr_t): qboolean;
begin
  Result := (adr.type_ = NA_LOOPBACK);
end;

function NET_CompareBaseAdr(const a, b: netadr_t): qboolean;
begin
  if a.type_ <> b.type_ then
    Result := False
  else if a.type_ = NA_LOOPBACK then
    Result := True
  else if a.type_ = NA_IP then
    Result := (a.ip[0] = b.ip[0]) and (a.ip[1] = b.ip[1]) and
              (a.ip[2] = b.ip[2]) and (a.ip[3] = b.ip[3])
  else
    Result := False;
end;

function NET_CompareAdr(const a, b: netadr_t): qboolean;
begin
  if not NET_CompareBaseAdr(a, b) then
    Result := False
  else
    Result := (a.port = b.port);
end;

procedure NET_Sleep(msec: Integer);
begin
  if msec > 0 then
    Sleep(msec);
end;

end.
