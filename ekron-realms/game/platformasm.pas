unit PlatformASM;

{$mode objfpc}{$H+}

interface

function GetCPUArch: string;
procedure FastMemCopy(dest, src: Pointer; count: SizeInt);

implementation

uses
  SysUtils;

function GetCPUArch: string;
begin
  {$IFDEF CPUAARCH64}
    {$IFDEF DARWIN}
    Result := 'macOS ARM64 (Apple Silicon)';
    {$ELSE}
    {$IFDEF MSWINDOWS}
    Result := 'Windows ARM64';
    {$ELSE}
    Result := 'Linux ARM64';
    {$ENDIF}
    {$ENDIF}
  {$ELSE}
  {$IFDEF CPUX86_64}
    {$IFDEF MSWINDOWS}
    Result := 'Windows x86-64';
    {$ELSE}
    {$IFDEF DARWIN}
    Result := 'macOS x86-64';
    {$ELSE}
    Result := 'Linux x86-64';
    {$ENDIF}
    {$ENDIF}
  {$ELSE}
  Result := 'Unknown Architecture';
  {$ENDIF}
  {$ENDIF}
end;

procedure FastMemCopy(dest, src: Pointer; count: SizeInt);
{$IFDEF PUREPASCAL}
begin
  Move(src^, dest^, count);
end;
{$ELSE}
{$IFDEF CPUAARCH64}
// ARM64: load/store 32 bytes per iteration using NEON Q registers
asm
  CBZ  X2, @done
  CMP  X2, #32
  B.LT @tail

@loop32:
  LDP  Q0, Q1, [X1], #32
  STP  Q0, Q1, [X0], #32
  SUBS X2, X2, #32
  B.GE @loop32

@tail:
  CBZ  X2, @done
@tail_loop:
  LDRB W3, [X1], #1
  STRB W3, [X0], #1
  SUBS X2, X2, #1
  B.NE @tail_loop

@done:
end;
{$ELSE}
{$IFDEF CPUX86_64}
// x86-64: copy 16 bytes per iteration using XMM registers (SSE2)
{$ASMMODE intel}
asm
  // RCX = dest, RDX = src, R8 = count  (Windows ABI)
  // RDI = dest, RSI = src, RDX = count (System V / Linux ABI)
  {$IFDEF MSWINDOWS}
  // Windows x64: first three args in RCX, RDX, R8
  TEST  R8, R8
  JZ    @done
  CMP   R8, 16
  JL    @tail
@loop16:
  MOVDQU XMM0, [RDX]
  MOVDQU [RCX], XMM0
  ADD   RCX, 16
  ADD   RDX, 16
  SUB   R8, 16
  JGE   @loop16
  TEST  R8, R8
  JZ    @done
@tail:
  MOV   AL, [RDX]
  MOV   [RCX], AL
  INC   RCX
  INC   RDX
  DEC   R8
  JNZ   @tail
  {$ELSE}
  // System V AMD64 ABI: RDI=dest, RSI=src, RDX=count
  TEST  RDX, RDX
  JZ    @done
  CMP   RDX, 16
  JL    @tail
@loop16:
  MOVDQU XMM0, [RSI]
  MOVDQU [RDI], XMM0
  ADD   RDI, 16
  ADD   RSI, 16
  SUB   RDX, 16
  JGE   @loop16
  TEST  RDX, RDX
  JZ    @done
@tail:
  MOV   AL, [RSI]
  MOV   [RDI], AL
  INC   RDI
  INC   RSI
  DEC   RDX
  JNZ   @tail
  {$ENDIF}
@done:
end;
{$ELSE}
begin
  Move(src^, dest^, count);
end;
{$ENDIF}
{$ENDIF}
{$ENDIF}

end.
