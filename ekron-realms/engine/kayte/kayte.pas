unit kayte;

{$mode objfpc}{$H+}

interface

type
  TInstruction = (NOP, LOAD, ADD, SUB, HALT, IRC_HELP, IRC_WHOIS, IRC_SERVER,
    IRC_CONNECT, IF_COND, ELSE_COND, ENDIF, CASE_COND, ENDCASE);

  TVirtualMachine = class
  private
    FMemory: array of Byte;
    FRegisters: array of Integer;
    FPC: Integer;
    FRunning: Boolean;
  public
    procedure Init(MemorySize: Integer; RegisterCount: Integer);
    procedure Run;
  end;

implementation

procedure TVirtualMachine.Init(MemorySize: Integer; RegisterCount: Integer);
begin
  if (MemorySize > 0) and (RegisterCount > 0) then
  begin
    SetLength(FMemory, MemorySize);
    FillChar(FMemory[0], MemorySize, 0);
    SetLength(FRegisters, RegisterCount);
    FillChar(FRegisters[0], RegisterCount * SizeOf(Integer), 0);
    FPC := 0;
    FRunning := True;
  end;
end;

procedure TVirtualMachine.Run;
begin
  // stub
end;

end.
