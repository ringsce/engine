{$mode objfpc}
{$modeswitch objectivec1}
{$linkframework CoreAudio}
{$linkframework AudioToolbox}

unit snd_mac;

interface

uses
  MacOSAll, SysUtils;

// Use libc memset directly so the audio callback doesn't touch the FPC RTL.
procedure memset(dst: Pointer; c: LongInt; n: NativeUInt); cdecl; external 'c';

const
  SND_RATE     = 22050;
  SND_CHANNELS = 2;
  SND_BITS     = 16;
  BUFFER_SIZE  = 4096; // bytes per audio callback buffer
  NUM_BUFFERS  = 3;

type
  TAudioQueueCallback = procedure (
    inUserData: Pointer;
    inAQ: AudioQueueRef;
    inBuffer: AudioQueueBufferRef
  ); mwpascal;

var
  AudioQueue: AudioQueueRef;
  Buffers: array[0..NUM_BUFFERS-1] of AudioQueueBufferRef;

procedure InitAudio;

function  SNDDMA_Init: Boolean;
function  SNDDMA_GetDMAPos: Integer;
procedure SNDDMA_BeginPainting;
procedure SNDDMA_Submit;
procedure SNDDMA_Shutdown;

implementation

uses
  snd_dma;

procedure AudioCallback(
  inUserData: Pointer;
  inAQ: AudioQueueRef;
  inBuffer: AudioQueueBufferRef
); mwpascal;
var
  BufferData: PByte;
begin
  if inBuffer = nil then Exit;

  BufferData := PByte(inBuffer^.mAudioData);
  inBuffer^.mAudioDataByteSize := BUFFER_SIZE;

  // Output silence using libc memset — safe to call from a CoreAudio RT thread.
  memset(BufferData, 0, BUFFER_SIZE);

  if inAQ <> nil then
    AudioQueueEnqueueBuffer(inAQ, inBuffer, 0, nil);
end;

procedure InitAudio;
var
  Format: AudioStreamBasicDescription;
  BytesPerFrame: Integer;
  i: Integer;
begin
  BytesPerFrame := SND_CHANNELS * (SND_BITS div 8);

  FillChar(Format, SizeOf(Format), 0);
  Format.mSampleRate       := SND_RATE;
  Format.mFormatID         := kAudioFormatLinearPCM;
  Format.mFormatFlags      := kLinearPCMFormatFlagIsSignedInteger or kLinearPCMFormatFlagIsPacked;
  Format.mBitsPerChannel   := SND_BITS;
  Format.mChannelsPerFrame := SND_CHANNELS;
  Format.mBytesPerFrame    := BytesPerFrame;
  Format.mBytesPerPacket   := BytesPerFrame;
  Format.mFramesPerPacket  := 1;

  if AudioQueueNewOutput(Format, @AudioCallback, nil, nil, nil, 0, AudioQueue) <> 0 then
  begin
    WriteLn('snd_mac: Failed to create audio queue');
    Exit;
  end;

  for i := 0 to NUM_BUFFERS - 1 do
  begin
    if AudioQueueAllocateBuffer(AudioQueue, BUFFER_SIZE, Buffers[i]) <> 0 then
    begin
      WriteLn('snd_mac: Failed to allocate buffer ', i);
      Exit;
    end;
    // Pre-fill with silence; AudioCallback skips enqueue when inAQ=nil
    FillChar(Buffers[i]^.mAudioData^, BUFFER_SIZE, 0);
    Buffers[i]^.mAudioDataByteSize := BUFFER_SIZE;
    AudioQueueEnqueueBuffer(AudioQueue, Buffers[i], 0, nil);
  end;

  AudioQueueStart(AudioQueue, nil);
end;

function SNDDMA_Init: Boolean;
const
  SND_SAMPLES = 32768;
begin
  dma.channels         := SND_CHANNELS;
  dma.samplebits       := SND_BITS;
  dma.speed            := SND_RATE;
  dma.samples          := SND_SAMPLES;
  dma.samplepos        := 0;
  dma.submission_chunk := 1;
  GetMem(dma.buffer, SND_SAMPLES * SND_CHANNELS * (SND_BITS div 8));
  FillChar(dma.buffer^, SND_SAMPLES * SND_CHANNELS * (SND_BITS div 8), 0);
  InitAudio;
  Result := True;
end;

function SNDDMA_GetDMAPos: Integer;
begin
  Result := dma.samplepos;
end;

procedure SNDDMA_BeginPainting;
begin
end;

procedure SNDDMA_Submit;
begin
  Inc(dma.samplepos, dma.submission_chunk);
  if dma.samplepos >= dma.samples then
    dma.samplepos := 0;
end;

procedure SNDDMA_Shutdown;
begin
  if dma.buffer <> nil then
  begin
    FreeMem(dma.buffer);
    dma.buffer := nil;
  end;
end;

initialization
finalization
  if AudioQueue <> nil then
  begin
    AudioQueueStop(AudioQueue, True);
    AudioQueueDispose(AudioQueue, True);
    AudioQueue := nil;
  end;

end.

