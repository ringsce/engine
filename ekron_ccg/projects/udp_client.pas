unit udp_client;
{
  Minimal interactive test client for ccg_server.

  Build:  fpc ccg_client.pas
  Run:    ./ccg_client [server-ip]    (default 127.0.0.1)

  Commands at the prompt:
    p <i>     play hand[i]
    a <i> <t> attack with board[i], target = -1 for face or board index
    e         end turn
    q         quit
}

{$mode ObjFPC}{$H+}

interface

uses
  Classes, SysUtils ,Sockets, BaseUnix;

implementation

const
  SERVER_PORT = 27015;
  BUFFER_SIZE = 1024;
  MAX_HAND    = 10;
  MAX_BOARD   = 7;

  PKT_HELLO      = 1;
  PKT_WELCOME    = 2;
  PKT_GAME_START = 3;
  PKT_PLAY_CARD  = 4;
  PKT_ATTACK     = 5;
  PKT_END_TURN   = 6;
  PKT_GAME_STATE = 7;
  PKT_GAME_OVER  = 8;
  PKT_DISCONNECT = 10;

type
  TPacketHeader = packed record
    PacketType : Byte;
    Sequence   : Word;
    AckNum     : Word;
  end;

  TCard = packed record
    Id, Cost, Attack, Health, CanAttack, SKILL, STAMINA, LUCK, WISDOM, MANEUVER : Byte;
  end;
  // Note: Id is Word in server; matching here
  TCardServer = packed record
    Id        : Word;
    Cost      : Byte;
    Attack    : Byte;
    Health    : Byte;
    SKILL     : Byte;
    STAMINA   : Byte;
    LUCK      : Byte;
    WISDOM    : Byte;
    MANEUVER  : Byte;
    CanAttack : Byte;
  end;

  TStateMsg = packed record
    CurrentTurn  : Byte;
    TurnNumber   : Word;
    P0Health     : SmallInt;
    P1Health     : SmallInt;
    P0Mana       : Byte;
    P0MaxMana    : Byte;
    P1Mana       : Byte;
    P1MaxMana    : Byte;
    P0HandCount  : Byte;
    P1HandCount  : Byte;
    P0BoardCount : Byte;
    P1BoardCount : Byte;
    P0Board      : array[0..MAX_BOARD-1] of TCardServer;
    P1Board      : array[0..MAX_BOARD-1] of TCardServer;
    YourHand     : array[0..MAX_HAND-1] of TCardServer;
    YourHandLen  : Byte;
  end;

var
  Sock     : TSocket;
  SrvAddr  : TInetSockAddr;
  MyId     : Byte = 255;
  GameOn   : Boolean = False;

procedure Send(PacketType: Byte; const Payload; Size: Integer);
var
  Buffer : array[0..BUFFER_SIZE-1] of Byte;
  Header : TPacketHeader;
  Total  : Integer;
begin
  Header.PacketType := PacketType;
  Header.Sequence   := 0;
  Header.AckNum     := 0;
  Move(Header, Buffer[0], SizeOf(Header));
  if Size > 0 then Move(Payload, Buffer[SizeOf(Header)], Size);
  Total := SizeOf(Header) + Size;
  fpSendTo(Sock, @Buffer, Total, 0, @SrvAddr, SizeOf(SrvAddr));
end;

end.

