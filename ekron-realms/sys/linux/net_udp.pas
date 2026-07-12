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
  SysUtils, BaseUnix, q_shlinux;

var
  ip_sockets: array[netsrc_t] of cint;

procedure NET_Init;
var
  s: netsrc_t;
begin
  for s := Low(netsrc_t) to High(netsrc_t) do
    ip_sockets[s] := -1;
end;

procedure NET_Shutdown;
var
  s: netsrc_t;
begin
  for s := Low(netsrc_t) to High(netsrc_t) do
    if ip_sockets[s] <> -1 then
    begin
      fpclose(ip_sockets[s]);
      ip_sockets[s] := -1;
    end;
end;

procedure NET_Config(multiplayer: qboolean); begin end;

function NET_GetPacket(sock: netsrc_t; var net_from: netadr_t; var net_message: sizebuf_t): qboolean;
begin
  Result := False;
end;

procedure NET_SendPacket(sock: netsrc_t; length: Integer; data: Pointer; const to_: netadr_t);
begin
end;

function NET_StringToAdr(s: PChar; var a: netadr_t): qboolean;
var
  parts: TStringArray;
  i:     Integer;
  host:  string;
  port:  Word;
  colon: Integer;
  addr:  string;
begin
  Result := False;
  FillChar(a, SizeOf(a), 0);
  addr := string(s);
  colon := Pos(':', addr);
  if colon > 0 then
  begin
    host := Copy(addr, 1, colon - 1);
    port := StrToIntDef(Copy(addr, colon + 1, MaxInt), 27910);
  end else
  begin
    host := addr;
    port := 27910;
  end;
  if host = 'localhost' then
  begin
    a.ip[0] := 127; a.ip[1] := 0; a.ip[2] := 0; a.ip[3] := 1;
    a.port := htons(port);
    a.type_ := NA_IP;
    Result := True;
    Exit;
  end;
  parts := host.Split(['.']);
  if Length(parts) = 4 then
  begin
    for i := 0 to 3 do
      a.ip[i] := StrToIntDef(parts[i], 0);
    a.port  := htons(port);
    a.type_ := NA_IP;
    Result  := True;
  end;
end;

function NET_IsLocalAddress(const adr: netadr_t): qboolean;
begin
  Result := (adr.ip[0] = 127) and (adr.ip[1] = 0) and
            (adr.ip[2] = 0)   and (adr.ip[3] = 1);
end;

function NET_CompareBaseAdr(const a, b: netadr_t): qboolean;
begin
  Result := (a.type_ = b.type_) and
            (a.ip[0] = b.ip[0]) and (a.ip[1] = b.ip[1]) and
            (a.ip[2] = b.ip[2]) and (a.ip[3] = b.ip[3]);
end;

function NET_CompareAdr(const a, b: netadr_t): qboolean;
begin
  Result := NET_CompareBaseAdr(a, b) and (a.port = b.port);
end;

procedure NET_Sleep(msec: Integer);
begin
  Sleep(msec);
end;

end.
