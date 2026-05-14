unit SDL_Audio;
{$mode objfpc}{$H+}
interface
procedure SDLAudio_Init;
procedure SDLAudio_PlayDice;
procedure SDLAudio_Shutdown;
implementation
uses SDL2, SDL2_mixer;
var DiceSound: PMix_Chunk = nil; Initialized: Boolean = False;
procedure SDLAudio_Init;
begin
  if Initialized then Exit;
  if SDL_InitSubSystem(SDL_INIT_AUDIO) < 0 then Exit;
  if Mix_OpenAudio(44100, MIX_DEFAULT_FORMAT, 2, 2048) < 0 then Exit;
  DiceSound := Mix_LoadWAV(PChar('assets/sound/dice.wav'));
  Initialized := True;
end;
procedure SDLAudio_PlayDice;
begin
  if (Initialized) and (DiceSound <> nil) then Mix_PlayChannel(-1, DiceSound, 0);
end;
procedure SDLAudio_Shutdown;
begin
  if DiceSound <> nil then Mix_FreeChunk(DiceSound);
  Mix_CloseAudio;
  SDL_QuitSubSystem(SDL_INIT_AUDIO);
  Initialized := False;
end;
end.