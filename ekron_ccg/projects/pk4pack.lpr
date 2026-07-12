program pk4pack;

{$mode objfpc}{$H+}

// Packs a folder into an encrypted .pk4 archive for the game to load at
// runtime (see PK4Archive.pas / AssetsManager.pas).
//
// Usage: pk4pack <source folder> <output .pk4> [key]
// If no key is given, DEFAULT_PK4_KEY (also baked into AssetsManager.pas)
// is used - change both together if you want a non-default key.

uses
  Classes, SysUtils, PK4Archive;

const
  DEFAULT_PK4_KEY = 'EkronOldLands-pk4-2026';

var
  SourceFolder, OutputFile, Key: string;
  Writer: TPK4Writer;
  OutSize: Int64;
  SizeCheck: TFileStream;
begin
  if ParamCount < 2 then
  begin
    WriteLn('Usage: pk4pack <source folder> <output .pk4> [key]');
    Halt(1);
  end;

  SourceFolder := ParamStr(1);
  OutputFile   := ParamStr(2);
  if ParamCount >= 3 then
    Key := ParamStr(3)
  else
    Key := DEFAULT_PK4_KEY;

  if not DirectoryExists(SourceFolder) then
  begin
    WriteLn('Source folder not found: ', SourceFolder);
    Halt(1);
  end;

  WriteLn('Packing ', SourceFolder, ' -> ', OutputFile, ' ...');

  Writer := TPK4Writer.Create(Key);
  try
    Writer.AddFolder(SourceFolder);
    Writer.SaveToFile(OutputFile);
  finally
    Writer.Free;
  end;

  SizeCheck := TFileStream.Create(OutputFile, fmOpenRead);
  try
    OutSize := SizeCheck.Size;
  finally
    SizeCheck.Free;
  end;
  WriteLn('Done: ', OutputFile, ' (', OutSize div 1024, ' KB)');
end.
