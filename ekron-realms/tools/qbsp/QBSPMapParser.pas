{$ALIGN ON}{$MINENUMSIZE 4}
unit QBSPMapParser;

{$IFDEF FPC}
  {$MODE Delphi}
{$ENDIF}

// Reads the .map files written by the Level Editor (levelmapio.cpp) -
// one worldspawn entity, one 6-plane box brush per object, plus whatever
// other entities got hand-added. Only understands axis-aligned boxes;
// anything else is a parse error rather than a guess.

interface

uses
  SysUtils, StrUtils, Classes, q_shared;

const
  FacePosX = 0; // east
  FaceNegX = 1; // west
  FacePosY = 2; // north
  FaceNegY = 3; // south
  FacePosZ = 4; // top
  FaceNegZ = 5; // bottom
  FaceCount = 6;

type
  TQBrush = record
    mins, maxs: vec3_t;
    texture: array[0..FaceCount - 1] of string; // '' = untextured ("notexture")
  end;

  TQEntity = record
    // Verbatim "key" "value" lines from the entity body (no braces, no
    // brush blocks - those are pulled out into the global brush list).
    rawLines: array of string;
  end;

  TQMapData = record
    brushes: array of TQBrush;
    entities: array of TQEntity;
  end;

function ParseMapFile(const filePath: string; var mapData: TQMapData; var errorMsg: string): Boolean;

implementation

type
  TQPlanePoints = record
    p1, p2, p3: vec3_t;
    texture: string;
  end;

// Splits a string on runs of whitespace. Simple manual scan - the grammar
// never needs quoted-string-with-spaces handling for plane lines.
procedure SplitWords(const s: string; out words: array of string; out count: Integer);
var
  i, len, start: Integer;
  inWord: Boolean;
begin
  count := 0;
  len := Length(s);
  i := 1;
  inWord := False;
  start := 1;
  while i <= len + 1 do
  begin
    if (i > len) or (s[i] = ' ') or (s[i] = #9) then
    begin
      if inWord then
      begin
        if count <= High(words) then
        begin
          words[count] := Copy(s, start, i - start);
          Inc(count);
        end;
        inWord := False;
      end;
    end
    else if not inWord then
    begin
      inWord := True;
      start := i;
    end;
    Inc(i);
  end;
end;

function ParsePoint(const s: string; out p: vec3_t; out ok: Boolean): Boolean;
var
  words: array[0..7] of string;
  count: Integer;
  fs: TFormatSettings;
begin
  fs := DefaultFormatSettings;
  fs.DecimalSeparator := '.';
  SplitWords(Trim(s), words, count);
  ok := count = 3;
  Result := ok;
  if not ok then Exit;
  try
    p[0] := StrToFloat(words[0], fs);
    p[1] := StrToFloat(words[1], fs);
    p[2] := StrToFloat(words[2], fs);
  except
    ok := False;
    Result := False;
  end;
end;

// "( x y z ) ( x y z ) ( x y z ) texturename xoff yoff rot xscale yscale"
// We only keep the three points and the texture name; offset/rotation/
// scale are read and thrown away (the editor always writes "0 0 0 1 1").
function ParsePlaneLine(const line: string; out plane: TQPlanePoints): Boolean;
var
  pos1, open, close: Integer;
  pointStrs: array[0..2] of string;
  i: Integer;
  rest: string;
  words: array[0..7] of string;
  wcount: Integer;
  ok: Boolean;
begin
  Result := False;
  pos1 := 1;
  for i := 0 to 2 do
  begin
    open := PosEx('(', line, pos1);
    if open = 0 then Exit;
    close := PosEx(')', line, open + 1);
    if close = 0 then Exit;
    pointStrs[i] := Copy(line, open + 1, close - open - 1);
    pos1 := close + 1;
  end;

  if not ParsePoint(pointStrs[0], plane.p1, ok) then Exit;
  if not ParsePoint(pointStrs[1], plane.p2, ok) then Exit;
  if not ParsePoint(pointStrs[2], plane.p3, ok) then Exit;

  rest := Trim(Copy(line, pos1, MaxInt));
  SplitWords(rest, words, wcount);
  if wcount < 1 then Exit;

  plane.texture := words[0];
  if plane.texture = 'notexture' then
    plane.texture := '';

  Result := True;
end;

const
  kEps: Single = 0.01;

function NearlyEqual(a, b: Single): Boolean;
begin
  Result := Abs(a - b) < kEps;
end;

// Figures out which of the 6 box faces a plane (3 points, one coord
// constant across all of them) represents. -1 if it isn't axis-aligned.
function ClassifyFace(const pl: TQPlanePoints; const bmin, bmax: vec3_t): Integer;
var
  xs, ys, zs: array[0..2] of Single;
begin
  Result := -1;
  xs[0] := pl.p1[0]; xs[1] := pl.p2[0]; xs[2] := pl.p3[0];
  ys[0] := pl.p1[1]; ys[1] := pl.p2[1]; ys[2] := pl.p3[1];
  zs[0] := pl.p1[2]; zs[1] := pl.p2[2]; zs[2] := pl.p3[2];

  if NearlyEqual(xs[0], xs[1]) and NearlyEqual(xs[1], xs[2]) then
  begin
    if NearlyEqual(xs[0], bmin[0]) then Result := FaceNegX
    else if NearlyEqual(xs[0], bmax[0]) then Result := FacePosX;
  end
  else if NearlyEqual(ys[0], ys[1]) and NearlyEqual(ys[1], ys[2]) then
  begin
    if NearlyEqual(ys[0], bmin[1]) then Result := FaceNegY
    else if NearlyEqual(ys[0], bmax[1]) then Result := FacePosY;
  end
  else if NearlyEqual(zs[0], zs[1]) and NearlyEqual(zs[1], zs[2]) then
  begin
    if NearlyEqual(zs[0], bmin[2]) then Result := FaceNegZ
    else if NearlyEqual(zs[0], bmax[2]) then Result := FacePosZ;
  end;
end;

function FinishBrush(const planes: array of TQPlanePoints; planeCount: Integer;
  out brush: TQBrush; out errorMsg: string): Boolean;
var
  bmin, bmax: vec3_t;
  i, axis, face: Integer;
  pts: array[0..2] of vec3_t;
  haveFace: array[0..FaceCount - 1] of Boolean;
begin
  Result := False;
  if planeCount <> FaceCount then
  begin
    errorMsg := Format('brush has %d planes (expected %d) - non-box brushes are not supported', [planeCount, FaceCount]);
    Exit;
  end;

  bmin := planes[0].p1;
  bmax := planes[0].p1;
  for i := 0 to planeCount - 1 do
  begin
    pts[0] := planes[i].p1; pts[1] := planes[i].p2; pts[2] := planes[i].p3;
    for axis := 0 to 2 do
    begin
      if pts[0][axis] < bmin[axis] then bmin[axis] := pts[0][axis];
      if pts[1][axis] < bmin[axis] then bmin[axis] := pts[1][axis];
      if pts[2][axis] < bmin[axis] then bmin[axis] := pts[2][axis];
      if pts[0][axis] > bmax[axis] then bmax[axis] := pts[0][axis];
      if pts[1][axis] > bmax[axis] then bmax[axis] := pts[1][axis];
      if pts[2][axis] > bmax[axis] then bmax[axis] := pts[2][axis];
    end;
  end;

  for face := 0 to FaceCount - 1 do
  begin
    haveFace[face] := False;
    brush.texture[face] := '';
  end;

  for i := 0 to planeCount - 1 do
  begin
    face := ClassifyFace(planes[i], bmin, bmax);
    if face < 0 then
    begin
      errorMsg := 'brush is not axis-aligned - non-box brushes are not supported';
      Exit;
    end;
    if haveFace[face] then
    begin
      errorMsg := 'brush has a duplicate face - not a brush this tool wrote';
      Exit;
    end;
    haveFace[face] := True;
    brush.texture[face] := planes[i].texture;
  end;

  brush.mins := bmin;
  brush.maxs := bmax;
  Result := True;
end;

function ParseMapFile(const filePath: string; var mapData: TQMapData; var errorMsg: string): Boolean;
var
  lines: TStringList;
  lineIdx, depth: Integer;
  line: string;
  inBrush: Boolean;
  brushPlanes: array[0..63] of TQPlanePoints; // generous headroom; box brushes need exactly 6
  brushPlaneCount: Integer;
  curEntityLines: array of string;
  curEntityLineCount: Integer;
  brush: TQBrush;
  perBrushError: string;

  procedure AppendEntityLine(const s: string);
  begin
    if curEntityLineCount >= Length(curEntityLines) then
      SetLength(curEntityLines, Length(curEntityLines) * 2 + 4);
    curEntityLines[curEntityLineCount] := s;
    Inc(curEntityLineCount);
  end;

  procedure FlushEntity;
  var
    e: TQEntity;
    i: Integer;
  begin
    SetLength(e.rawLines, curEntityLineCount);
    for i := 0 to curEntityLineCount - 1 do
      e.rawLines[i] := curEntityLines[i];
    SetLength(mapData.entities, Length(mapData.entities) + 1);
    mapData.entities[High(mapData.entities)] := e;
    curEntityLineCount := 0;
  end;

begin
  Result := False;
  // brushPlanes has string fields - zero it first or assigning into an
  // unused slot tries to release garbage stack memory as a string ref.
  FillChar(brushPlanes, SizeOf(brushPlanes), 0);
  SetLength(mapData.brushes, 0);
  SetLength(mapData.entities, 0);
  SetLength(curEntityLines, 8);
  curEntityLineCount := 0;

  lines := TStringList.Create;
  try
    try
      lines.LoadFromFile(filePath);
    except
      on E: Exception do
      begin
        errorMsg := 'cannot read ' + filePath + ': ' + E.Message;
        Exit;
      end;
    end;

    depth := 0;
    inBrush := False;
    brushPlaneCount := 0;

    for lineIdx := 0 to lines.Count - 1 do
    begin
      line := Trim(lines[lineIdx]);
      if (line = '') or (Copy(line, 1, 2) = '//') then Continue;

      if line = '{' then
      begin
        Inc(depth);
        if depth = 2 then
        begin
          inBrush := True;
          brushPlaneCount := 0;
        end
        else if depth > 2 then
        begin
          errorMsg := Format('line %d: unexpected nested "{" (depth %d)', [lineIdx + 1, depth]);
          Exit;
        end;
        Continue;
      end;

      if line = '}' then
      begin
        if depth = 2 then
        begin
          if inBrush then
          begin
            if not FinishBrush(brushPlanes, brushPlaneCount, brush, perBrushError) then
            begin
              errorMsg := Format('line %d: %s', [lineIdx + 1, perBrushError]);
              Exit;
            end;
            SetLength(mapData.brushes, Length(mapData.brushes) + 1);
            mapData.brushes[High(mapData.brushes)] := brush;
            inBrush := False;
          end;
        end
        else if depth = 1 then
          FlushEntity
        else if depth <= 0 then
        begin
          errorMsg := Format('line %d: unmatched "}"', [lineIdx + 1]);
          Exit;
        end;
        Dec(depth);
        Continue;
      end;

      if depth = 2 then
      begin
        if brushPlaneCount > High(brushPlanes) then
        begin
          errorMsg := Format('line %d: brush has too many plane lines', [lineIdx + 1]);
          Exit;
        end;
        if not ParsePlaneLine(line, brushPlanes[brushPlaneCount]) then
        begin
          errorMsg := Format('line %d: malformed plane line: %s', [lineIdx + 1, line]);
          Exit;
        end;
        Inc(brushPlaneCount);
      end
      else if depth = 1 then
        AppendEntityLine(line);
      // depth = 0 lines outside any entity are ignored (shouldn't occur in
      // a well-formed file, but no need to be hostile about stray text).
    end;

    if depth <> 0 then
    begin
      errorMsg := Format('unexpected end of file (%d unclosed "{")', [depth]);
      Exit;
    end;

    Result := True;
  finally
    lines.Free;
  end;
end;

end.
