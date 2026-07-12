unit snd_win;

{$mode objfpc}{$H+}

interface

uses
  q_shared;

type
  snddma_t = record
    samplebits: Integer;
    speed:      Integer;
    channels:   Integer;
    samples:    Integer;
    submission_chunk: Integer;
    samplepos:  Integer;
    buffer:     PByte;
  end;
  psnddma_t = ^snddma_t;

var
  dma: snddma_t;

function  SNDDMA_Init: qboolean;
procedure SNDDMA_Shutdown;
procedure SNDDMA_BeginPainting;
procedure SNDDMA_Submit;
function  SNDDMA_GetDMAPos: Integer;

implementation

function SNDDMA_Init: qboolean; begin Result := False; end;
procedure SNDDMA_Shutdown;      begin end;
procedure SNDDMA_BeginPainting; begin end;
procedure SNDDMA_Submit;        begin end;
function SNDDMA_GetDMAPos: Integer; begin Result := 0; end;

end.
