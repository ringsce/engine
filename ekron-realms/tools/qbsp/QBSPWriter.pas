{$ALIGN ON}{$MINENUMSIZE 4}
unit QBSPWriter;

{$IFDEF FPC}
  {$MODE Delphi}
{$ENDIF}

// Writes a TQBuiltTree (QBSPTree) + parsed entities (QBSPMapParser) out as
// a real Quake2 .bsp, using qfiles.pas's record types directly so the
// layout can't drift from what CModel.pas actually loads.
//
// LUMP_VISIBILITY is written zero-length on purpose - CM_DecompressVis
// already treats that as "make everything visible," so there's nothing to
// hand-encode. LUMP_AREAS gets one trivial area instead of zero, because
// CM_WriteAreaBits never sets a visibility bit at all when numareas=0.

interface

uses
  SysUtils, Classes, q_shared, qfiles, QBSPMapParser, QBSPTree;

function WriteBSPFile(const filePath: string; const tree: TQBuiltTree;
  const entities: array of TQEntity; out errorMsg: string): Boolean;

implementation

type
  TLumpRange = record fileofs, filelen: Integer; end;

function PadTo4(stream: TStream): Integer;
var
  zero: Byte;
begin
  zero := 0;
  while (stream.Position mod 4) <> 0 do
    stream.WriteBuffer(zero, 1);
  Result := stream.Position;
end;

function BuildEntityString(const entities: array of TQEntity): AnsiString;
var
  i, j: Integer;
  s: AnsiString;
begin
  s := '';
  for i := 0 to High(entities) do
  begin
    s := s + '{' + #10;
    for j := 0 to High(entities[i].rawLines) do
      s := s + AnsiString(entities[i].rawLines[j]) + #10;
    s := s + '}' + #10;
  end;
  Result := s + #0;
end;

// Dedupes (va,vb) corner pairs into LUMP_EDGES, returning the signed
// surfedge value (e>=0 walks the edge forward, e<0 walks it backward -
// same convention the renderer's edge loader expects). Edge 0 is unused.
function FindOrAddEdge(var edges: array of dedge_t; var edgeCount: Integer; va, vb: Word): Integer;
var
  i: Integer;
begin
  for i := 1 to edgeCount - 1 do
  begin
    if (edges[i].v[0] = va) and (edges[i].v[1] = vb) then begin Result := i; Exit; end;
    if (edges[i].v[0] = vb) and (edges[i].v[1] = va) then begin Result := -i; Exit; end;
  end;
  edges[edgeCount].v[0] := va;
  edges[edgeCount].v[1] := vb;
  Result := edgeCount;
  Inc(edgeCount);
end;

function WriteBSPFile(const filePath: string; const tree: TQBuiltTree;
  const entities: array of TQEntity; out errorMsg: string): Boolean;
var
  stream: TFileStream;
  header: dheader_t;
  lumps: array[0..HEADER_LUMPS - 1] of TLumpRange;

  i, j, b, leafIdx: Integer;
  entStr: AnsiString;

  dvertexes: array of dvertex_t;
  dfaces: array of dface_t;
  dedges: array of dedge_t;
  edgeCount: Integer;
  surfedges: array of Integer;
  dleafs: array of dleaf_t;
  leaffaces: array of Word;
  leafbrushes: array of Word;
  dbrushes: array of dbrush_t;
  dbrushsides: array of dbrushside_t;
  dareas: array of darea_t;
  dmodels: array of dmodel_t;

  function BeginLump(idx: Integer): Integer;
  begin
    Result := stream.Position;
    lumps[idx].fileofs := Result;
  end;

  procedure EndLump(idx: Integer; startPos: Integer);
  begin
    lumps[idx].filelen := stream.Position - startPos;
    PadTo4(stream);
  end;

begin
  Result := False;
  errorMsg := '';

  if Length(tree.nodes) = 0 then
  begin
    errorMsg := 'tree has no nodes - cannot write a valid .bsp (CModel.pas requires at least one node)';
    Exit;
  end;

  // --- LUMP_VERTEXES ---
  SetLength(dvertexes, Length(tree.vertices));
  for i := 0 to High(tree.vertices) do
    dvertexes[i].point := tree.vertices[i];

  // --- LUMP_EDGES / LUMP_SURFEDGES / LUMP_FACES ---
  SetLength(dedges, Length(tree.faces) * 4 + 1);
  edgeCount := 1; // edge 0 reserved/unused
  SetLength(surfedges, Length(tree.faces) * 4);
  SetLength(dfaces, Length(tree.faces));
  for i := 0 to High(tree.faces) do
  begin
    dfaces[i].planenum := tree.faces[i].planenum;
    dfaces[i].side := tree.faces[i].side;
    dfaces[i].texinfo := tree.faces[i].texinfo;
    dfaces[i].firstedge := i * 4;
    dfaces[i].numedges := 4;
    for j := 0 to 3 do
      dfaces[i].styles[j] := 0;
    dfaces[i].lightofs := -1; // fullbright, no lighting pass yet

    for j := 0 to 3 do
      surfedges[i * 4 + j] := FindOrAddEdge(dedges, edgeCount,
        tree.faces[i].verts[j], tree.faces[i].verts[(j + 1) mod 4]);
  end;
  SetLength(dedges, edgeCount);

  // --- LUMP_LEAFS / LUMP_LEAFFACES / LUMP_LEAFBRUSHES ---
  SetLength(dleafs, Length(tree.leafs));
  SetLength(leaffaces, 0);
  SetLength(leafbrushes, 0);
  for leafIdx := 0 to High(tree.leafs) do
  begin
    dleafs[leafIdx] := tree.leafs[leafIdx];

    if (leafIdx <= High(tree.leafFaceLists)) and (Length(tree.leafFaceLists[leafIdx]) > 0) then
    begin
      dleafs[leafIdx].firstleafface := Length(leaffaces);
      dleafs[leafIdx].numleaffaces := Length(tree.leafFaceLists[leafIdx]);
      SetLength(leaffaces, Length(leaffaces) + Length(tree.leafFaceLists[leafIdx]));
      for j := 0 to High(tree.leafFaceLists[leafIdx]) do
        leaffaces[Length(leaffaces) - Length(tree.leafFaceLists[leafIdx]) + j] := tree.leafFaceLists[leafIdx][j];
    end
    else
    begin
      dleafs[leafIdx].firstleafface := 0;
      dleafs[leafIdx].numleaffaces := 0;
    end;

    if (leafIdx <= High(tree.leafBrushLists)) and (Length(tree.leafBrushLists[leafIdx]) > 0) then
    begin
      dleafs[leafIdx].firstleafbrush := Length(leafbrushes);
      dleafs[leafIdx].numleafbrushes := Length(tree.leafBrushLists[leafIdx]);
      SetLength(leafbrushes, Length(leafbrushes) + Length(tree.leafBrushLists[leafIdx]));
      for j := 0 to High(tree.leafBrushLists[leafIdx]) do
        leafbrushes[Length(leafbrushes) - Length(tree.leafBrushLists[leafIdx]) + j] := tree.leafBrushLists[leafIdx][j];
    end
    else
    begin
      dleafs[leafIdx].firstleafbrush := 0;
      dleafs[leafIdx].numleafbrushes := 0;
    end;
  end;

  // --- LUMP_BRUSHES / LUMP_BRUSHSIDES ---
  SetLength(dbrushes, Length(tree.brushSidePlanes));
  SetLength(dbrushsides, Length(tree.brushSidePlanes) * 6);
  for b := 0 to High(tree.brushSidePlanes) do
  begin
    dbrushes[b].firstside := b * 6;
    dbrushes[b].numsides := 6;
    dbrushes[b].contents := CONTENTS_SOLID;
    for j := 0 to 5 do
    begin
      dbrushsides[b * 6 + j].planenum := tree.brushSidePlanes[b][j];
      dbrushsides[b * 6 + j].texinfo := tree.brushSideTexinfo[b][j];
    end;
  end;

  // --- LUMP_AREAS (one trivial area, see note above) ---
  SetLength(dareas, 1);
  dareas[0].numareaportals := 0;
  dareas[0].firstareaportal := 0;

  // --- LUMP_MODELS (world only, no inline submodels yet) ---
  SetLength(dmodels, 1);
  dmodels[0].mins := tree.worldMins;
  dmodels[0].maxs := tree.worldMaxs;
  dmodels[0].origin[0] := 0; dmodels[0].origin[1] := 0; dmodels[0].origin[2] := 0;
  dmodels[0].headnode := tree.headnode;
  dmodels[0].firstface := 0;
  dmodels[0].numfaces := Length(tree.faces);

  entStr := BuildEntityString(entities);

  stream := TFileStream.Create(filePath, fmCreate);
  try
    FillChar(header, SizeOf(header), 0);
    stream.WriteBuffer(header, SizeOf(header)); // placeholder, rewritten at the end

    i := BeginLump(LUMP_ENTITIES);
    stream.WriteBuffer(entStr[1], Length(entStr));
    EndLump(LUMP_ENTITIES, i);

    i := BeginLump(LUMP_PLANES);
    if Length(tree.planes) > 0 then
      stream.WriteBuffer(tree.planes[0], Length(tree.planes) * SizeOf(dplane_t));
    EndLump(LUMP_PLANES, i);

    i := BeginLump(LUMP_VERTEXES);
    if Length(dvertexes) > 0 then
      stream.WriteBuffer(dvertexes[0], Length(dvertexes) * SizeOf(dvertex_t));
    EndLump(LUMP_VERTEXES, i);

    i := BeginLump(LUMP_VISIBILITY);
    EndLump(LUMP_VISIBILITY, i); // zero-length on purpose, see note above

    i := BeginLump(LUMP_NODES);
    stream.WriteBuffer(tree.nodes[0], Length(tree.nodes) * SizeOf(dnode_t));
    EndLump(LUMP_NODES, i);

    i := BeginLump(LUMP_TEXINFO);
    if Length(tree.texinfos) > 0 then
      stream.WriteBuffer(tree.texinfos[0], Length(tree.texinfos) * SizeOf(texinfo_t));
    EndLump(LUMP_TEXINFO, i);

    i := BeginLump(LUMP_FACES);
    if Length(dfaces) > 0 then
      stream.WriteBuffer(dfaces[0], Length(dfaces) * SizeOf(dface_t));
    EndLump(LUMP_FACES, i);

    i := BeginLump(LUMP_LIGHTING);
    EndLump(LUMP_LIGHTING, i); // empty - no lighting pass yet

    i := BeginLump(LUMP_LEAFS);
    if Length(dleafs) > 0 then
      stream.WriteBuffer(dleafs[0], Length(dleafs) * SizeOf(dleaf_t));
    EndLump(LUMP_LEAFS, i);

    i := BeginLump(LUMP_LEAFFACES);
    if Length(leaffaces) > 0 then
      stream.WriteBuffer(leaffaces[0], Length(leaffaces) * SizeOf(Word));
    EndLump(LUMP_LEAFFACES, i);

    i := BeginLump(LUMP_LEAFBRUSHES);
    if Length(leafbrushes) > 0 then
      stream.WriteBuffer(leafbrushes[0], Length(leafbrushes) * SizeOf(Word));
    EndLump(LUMP_LEAFBRUSHES, i);

    i := BeginLump(LUMP_EDGES);
    if Length(dedges) > 0 then
      stream.WriteBuffer(dedges[0], Length(dedges) * SizeOf(dedge_t));
    EndLump(LUMP_EDGES, i);

    i := BeginLump(LUMP_SURFEDGES);
    if Length(surfedges) > 0 then
      stream.WriteBuffer(surfedges[0], Length(surfedges) * SizeOf(Integer));
    EndLump(LUMP_SURFEDGES, i);

    i := BeginLump(LUMP_MODELS);
    stream.WriteBuffer(dmodels[0], Length(dmodels) * SizeOf(dmodel_t));
    EndLump(LUMP_MODELS, i);

    i := BeginLump(LUMP_BRUSHES);
    if Length(dbrushes) > 0 then
      stream.WriteBuffer(dbrushes[0], Length(dbrushes) * SizeOf(dbrush_t));
    EndLump(LUMP_BRUSHES, i);

    i := BeginLump(LUMP_BRUSHSIDES);
    if Length(dbrushsides) > 0 then
      stream.WriteBuffer(dbrushsides[0], Length(dbrushsides) * SizeOf(dbrushside_t));
    EndLump(LUMP_BRUSHSIDES, i);

    i := BeginLump(LUMP_POP);
    EndLump(LUMP_POP, i); // legacy/unused lump - left empty

    i := BeginLump(LUMP_AREAS);
    stream.WriteBuffer(dareas[0], Length(dareas) * SizeOf(darea_t));
    EndLump(LUMP_AREAS, i);

    i := BeginLump(LUMP_AREAPORTALS);
    EndLump(LUMP_AREAPORTALS, i); // no portals - single trivial area

    header.ident := IDBSPHEADER;
    header.version := BSPVERSION;
    for i := 0 to HEADER_LUMPS - 1 do
    begin
      header.lumps[i].fileofs := lumps[i].fileofs;
      header.lumps[i].filelen := lumps[i].filelen;
    end;
    stream.Position := 0;
    stream.WriteBuffer(header, SizeOf(header));

    Result := True;
  finally
    stream.Free;
  end;
end;

end.
