program qbsp;

{$APPTYPE CONSOLE}
{$IFDEF FPC}
  {$MODE Delphi}
{$ENDIF}

// Turns the box-brush .map files the Level Editor writes into a Quake2
// .bsp the engine can load. Usage: qbsp <input.map> -o <output.bsp>

uses
  SysUtils,
  QBSPMapParser in 'tools/qbsp/QBSPMapParser.pas',
  QBSPTree in 'tools/qbsp/QBSPTree.pas',
  QBSPWriter in 'tools/qbsp/QBSPWriter.pas';

var
  inputPath, outputPath: string;
  i: Integer;
  mapData: TQMapData;
  tree: TQBuiltTree;
  errorMsg: string;

procedure PrintUsage;
begin
  WriteLn('Usage: qbsp <input.map> -o <output.bsp>');
end;

begin
  inputPath := '';
  outputPath := '';

  i := 1;
  while i <= ParamCount do
  begin
    if (ParamStr(i) = '-o') and (i < ParamCount) then
    begin
      outputPath := ParamStr(i + 1);
      Inc(i, 2);
    end
    else
    begin
      if inputPath = '' then inputPath := ParamStr(i);
      Inc(i);
    end;
  end;

  if (inputPath = '') or (outputPath = '') then
  begin
    PrintUsage;
    Halt(1);
  end;

  if not FileExists(inputPath) then
  begin
    WriteLn('qbsp: error: input file not found: ', inputPath);
    Halt(1);
  end;

  WriteLn('qbsp: parsing ', inputPath, ' ...');
  if not ParseMapFile(inputPath, mapData, errorMsg) then
  begin
    WriteLn('qbsp: parse error: ', errorMsg);
    Halt(1);
  end;
  WriteLn('qbsp: parsed ', Length(mapData.brushes), ' brush(es), ',
    Length(mapData.entities), ' entit(y/ies)');

  WriteLn('qbsp: building BSP tree ...');
  if not BuildBSPTree(mapData.brushes, tree, errorMsg) then
  begin
    WriteLn('qbsp: build error: ', errorMsg);
    Halt(1);
  end;
  WriteLn('qbsp: ', Length(tree.nodes), ' node(s), ', Length(tree.leafs), ' leaf(s) (',
    tree.numClusters, ' cluster(s)), ', Length(tree.faces), ' face(s)');

  ForceDirectories(ExtractFilePath(ExpandFileName(outputPath)));

  WriteLn('qbsp: writing ', outputPath, ' ...');
  if not WriteBSPFile(outputPath, tree, mapData.entities, errorMsg) then
  begin
    WriteLn('qbsp: write error: ', errorMsg);
    Halt(1);
  end;

  WriteLn('qbsp: done.');
end.
