unit udp_server;
{
  Minimal 2-player UDP server for a Collectible Card Game.
  Server is authoritative: clients send intents, server validates and
  broadcasts the resulting state.

  Build:    fpc ccg_server.pas
  Run:      ./ccg_server
  Default port: 27015 UDP
}

{$mode ObjFPC}{$H+}

interface

uses
  Classes, SysUtils;

implementation

end.

