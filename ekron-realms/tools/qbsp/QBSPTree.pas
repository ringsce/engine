{$ALIGN ON}{$MINENUMSIZE 4}
unit QBSPTree;

{$IFDEF FPC}
  {$MODE Delphi}
{$ENDIF}

// Builds a Quake2 BSP tree out of axis-aligned box brushes (see
// QBSPMapParser). Since every brush is a box, splitting is just 1-D
// interval math instead of real polygon clipping, so this is a lot
// narrower than a general qbsp.
//
// No vis pass and no lighting pass yet: LUMP_VISIBILITY is left empty
// (CM_DecompressVis already treats that as "make everything visible") and
// every face is written fullbright (lightofs = -1).

interface

uses
  SysUtils, q_shared, qfiles, QBSPMapParser;

type
  TQFace = record
    planenum: Integer;
    side: Integer;           // 0 or 1 - side<>0 marks the face SURF_PLANEBACK on load
    texinfo: Integer;
    verts: array of Integer; // indices into GVertices, in winding order (always 4 for box faces)
  end;

  TQBuiltTree = record
    // Render geometry
    planes: array of dplane_t;
    nodes: array of dnode_t;
    leafs: array of dleaf_t;
    faces: array of TQFace;
    texinfos: array of texinfo_t;
    vertices: array of vec3_t;
    leafFaceLists: array of array of Integer; // per leaf (by leaf index), GFaces indices

    // Collision geometry (one dbrush_t per ORIGINAL input brush)
    brushSidePlanes: array of array[0..5] of Integer;  // per original brush, planenum per face orientation
    brushSideTexinfo: array of array[0..5] of Integer; // per original brush, texinfo per face orientation (-1 if none)
    leafBrushLists: array of array of Integer;          // per leaf (by leaf index), original-brush indices

    headnode: Integer;     // root node index (always >= 0 - the loader requires at least 1 real node)
    numClusters: Integer;
    worldMins, worldMaxs: vec3_t;
  end;

function BuildBSPTree(const brushes: array of TQBrush; out tree: TQBuiltTree; out errorMsg: string): Boolean;

implementation

const
  kEps: Single = 0.01;

function FEq(a, b: Single): Boolean; inline;
begin
  Result := Abs(a - b) < kEps;
end;

function FLessEq(a, b: Single): Boolean; inline;
begin
  Result := (a < b) or FEq(a, b);
end;

var
  GBrushes: array of TQBrush;       // original, never mutated
  GPlanes: array of dplane_t;
  GNodes: array of dnode_t;
  GLeafs: array of dleaf_t;
  GLeafCovering: array of array of Integer;  // parallel to GLeafs - original brush indices (solid leafs only)
  GLeafFaces: array of array of Integer;     // parallel to GLeafs - GFaces indices (empty leafs only)
  GFaces: array of TQFace;
  GTexinfos: array of texinfo_t;
  GVertices: array of vec3_t;
  GNumClusters: Integer;
  GNextLeaf: Integer; // leaf 0 is the dummy pre-allocated solid leaf

function FindOrAddPlane(axis: Integer; dist: Single): Integer;
var
  i: Integer;
  pl: dplane_t;
begin
  for i := 0 to High(GPlanes) do
    if (GPlanes[i]._type = axis) and FEq(GPlanes[i].dist, dist) then
    begin
      Result := i;
      Exit;
    end;
  pl.normal[0] := 0; pl.normal[1] := 0; pl.normal[2] := 0;
  pl.normal[axis] := 1.0;
  pl.dist := dist;
  pl._type := axis; // PLANE_X=0, PLANE_Y=1, PLANE_Z=2 - matches axis index directly
  SetLength(GPlanes, Length(GPlanes) + 1);
  GPlanes[High(GPlanes)] := pl;
  Result := High(GPlanes);
end;

function FindOrAddVertex(const p: vec3_t): Integer;
var
  i: Integer;
begin
  for i := 0 to High(GVertices) do
    if FEq(GVertices[i][0], p[0]) and FEq(GVertices[i][1], p[1]) and FEq(GVertices[i][2], p[2]) then
    begin
      Result := i;
      Exit;
    end;
  SetLength(GVertices, Length(GVertices) + 1);
  GVertices[High(GVertices)] := p;
  Result := High(GVertices);
end;

// Six fixed texture-axis pairs for axis-aligned faces with no
// rotation/scale/offset (the Level Editor never sets those) - restricted
// rows of the classic qbsp baseaxis table.
function MakeTexinfo(face: Integer; const textureName: string): texinfo_t;
var
  t: texinfo_t;
  i: Integer;
  nm: string;
begin
  FillChar(t, SizeOf(t), 0);
  case face of
    FacePosZ, FaceNegZ:
      begin
        t.vecs[0][0] := 1; t.vecs[0][1] := 0; t.vecs[0][2] := 0; t.vecs[0][3] := 0;
        t.vecs[1][0] := 0; t.vecs[1][1] := -1; t.vecs[1][2] := 0; t.vecs[1][3] := 0;
      end;
    FacePosX, FaceNegX:
      begin
        t.vecs[0][0] := 0; t.vecs[0][1] := 1; t.vecs[0][2] := 0; t.vecs[0][3] := 0;
        t.vecs[1][0] := 0; t.vecs[1][1] := 0; t.vecs[1][2] := -1; t.vecs[1][3] := 0;
      end;
  else // FacePosY, FaceNegY
    begin
      t.vecs[0][0] := 1; t.vecs[0][1] := 0; t.vecs[0][2] := 0; t.vecs[0][3] := 0;
      t.vecs[1][0] := 0; t.vecs[1][1] := 0; t.vecs[1][2] := -1; t.vecs[1][3] := 0;
    end;
  end;
  t.flags := 0;
  t.value := 0;
  t.nexttexinfo := -1;
  nm := textureName;
  if nm = '' then nm := 'notexture';
  FillChar(t.texture, SizeOf(t.texture), 0);
  for i := 1 to Length(nm) do
    if i <= High(t.texture) then
      t.texture[i - 1] := nm[i];
  Result := t;
end;

function FindOrAddTexinfo(face: Integer; const textureName: string): Integer;
var
  i: Integer;
  candidate: texinfo_t;
  nm: string;
begin
  nm := textureName;
  if nm = '' then nm := 'notexture';
  candidate := MakeTexinfo(face, nm);
  for i := 0 to High(GTexinfos) do
    if (GTexinfos[i].vecs[0][0] = candidate.vecs[0][0]) and
       (GTexinfos[i].vecs[0][1] = candidate.vecs[0][1]) and
       (GTexinfos[i].vecs[0][2] = candidate.vecs[0][2]) and
       (GTexinfos[i].vecs[1][0] = candidate.vecs[1][0]) and
       (GTexinfos[i].vecs[1][1] = candidate.vecs[1][1]) and
       (GTexinfos[i].vecs[1][2] = candidate.vecs[1][2]) and
       (StrPas(@GTexinfos[i].texture[0]) = StrPas(@candidate.texture[0])) then
    begin
      Result := i;
      Exit;
    end;
  SetLength(GTexinfos, Length(GTexinfos) + 1);
  GTexinfos[High(GTexinfos)] := candidate;
  Result := High(GTexinfos);
end;

// Emits one quad face. The 6 corner patterns below are fixed per
// orientation so the winding always gives an outward normal (checked by
// hand against Normal = (P2-P1) x (P3-P1)). `side` is 0 if the face points
// toward the node's front/children[0], 1 if it points toward the back.
procedure EmitFace(face: Integer; side: Integer; planenum: Integer;
  const texture: string; x0, x1, y0, y1, z0, z1: Single; leafIdx: Integer);
var
  f: TQFace;
  corners: array[0..3] of vec3_t;
  i, vi: Integer;
  facesIdx: Integer;
begin
  case face of
    FacePosX: begin // x = x1
      corners[0] := [x1,y0,z0]; corners[1] := [x1,y1,z0]; corners[2] := [x1,y1,z1]; corners[3] := [x1,y0,z1];
    end;
    FaceNegX: begin // x = x0
      corners[0] := [x0,y0,z0]; corners[1] := [x0,y0,z1]; corners[2] := [x0,y1,z1]; corners[3] := [x0,y1,z0];
    end;
    FacePosY: begin // y = y1
      corners[0] := [x0,y1,z0]; corners[1] := [x0,y1,z1]; corners[2] := [x1,y1,z1]; corners[3] := [x1,y1,z0];
    end;
    FaceNegY: begin // y = y0
      corners[0] := [x0,y0,z0]; corners[1] := [x1,y0,z0]; corners[2] := [x1,y0,z1]; corners[3] := [x0,y0,z1];
    end;
    FacePosZ: begin // z = z1
      corners[0] := [x0,y0,z1]; corners[1] := [x1,y0,z1]; corners[2] := [x1,y1,z1]; corners[3] := [x0,y1,z1];
    end;
  else // FaceNegZ, z = z0
      corners[0] := [x0,y0,z0]; corners[1] := [x0,y1,z0]; corners[2] := [x1,y1,z0]; corners[3] := [x1,y0,z0];
  end;

  f.planenum := planenum;
  f.side := side;
  f.texinfo := FindOrAddTexinfo(face, texture);
  SetLength(f.verts, 4);
  for i := 0 to 3 do
    f.verts[i] := FindOrAddVertex(corners[i]);

  SetLength(GFaces, Length(GFaces) + 1);
  facesIdx := High(GFaces);
  GFaces[facesIdx] := f;

  vi := Length(GLeafFaces[leafIdx]);
  SetLength(GLeafFaces[leafIdx], vi + 1);
  GLeafFaces[leafIdx][vi] := facesIdx;
end;

// Walks an already-built node/leaf (dnode_t.children convention: >=0 is a
// node index, <0 is -(leaf+1)) and collects the (u,v) footprint of every
// empty leaf whose bounds intersect [qmins,qmaxs], projected onto the two
// axes that aren't `axis`.
type
  TQRect = record umin, umax, vmin, vmax: Single; leaf: Integer; end;

procedure CollectEmptyRects(ref: Integer; const qmins, qmaxs: vec3_t; axis: Integer;
  var rects: array of TQRect; var rectCount: Integer);
var
  leafIdx: Integer;
  omins, omaxs: vec3_t;
  i, uAxis, vAxis: Integer;
begin
  if ref < 0 then
  begin
    leafIdx := -1 - ref;
    if GLeafs[leafIdx].contents = CONTENTS_SOLID then Exit;

    // Leaf bounds were clamped to Smallint when stored - re-derive a safe
    // overlap using the leaf's stored mins/maxs directly.
    for i := 0 to 2 do
    begin
      if qmins[i] > GLeafs[leafIdx].mins[i] then omins[i] := qmins[i] else omins[i] := GLeafs[leafIdx].mins[i];
      if qmaxs[i] < GLeafs[leafIdx].maxs[i] then omaxs[i] := qmaxs[i] else omaxs[i] := GLeafs[leafIdx].maxs[i];
    end;
    if (omins[0] >= omaxs[0] - kEps) or (omins[1] >= omaxs[1] - kEps) or (omins[2] >= omaxs[2] - kEps) then
      Exit; // degenerate/empty overlap

    case axis of
      0: begin uAxis := 1; vAxis := 2; end;
      1: begin uAxis := 0; vAxis := 2; end;
    else uAxis := 0; vAxis := 1;
    end;

    if rectCount <= High(rects) then
    begin
      rects[rectCount].umin := omins[uAxis];
      rects[rectCount].umax := omaxs[uAxis];
      rects[rectCount].vmin := omins[vAxis];
      rects[rectCount].vmax := omaxs[vAxis];
      rects[rectCount].leaf := leafIdx;
      Inc(rectCount);
    end;
    Exit;
  end;

  CollectEmptyRects(GNodes[ref].children[0], qmins, qmaxs, axis, rects, rectCount);
  CollectEmptyRects(GNodes[ref].children[1], qmins, qmaxs, axis, rects, rectCount);
end;

// For a brush face at `axis`/`dist` with outward normal sign `sign` (+1 or
// -1), looks for empty space on the side the normal points to (within the
// other sub-tree reference `otherRef`), and emits one face per empty leaf
// footprint found that overlaps this brush face's own (u,v) range.
procedure EmitBrushFaceAt(const b: TQBrush; faceOrientation: Integer; sign: Integer;
  axis: Integer; dist: Single; otherRef: Integer; side: Integer; planenum: Integer);
var
  qmins, qmaxs: vec3_t;
  rects: array[0..255] of TQRect;
  rectCount, i, uAxis, vAxis: Integer;
  x0, x1, y0, y1, z0, z1: Single;

  procedure SetAxisCoord(ax: Integer; v0, v1: Single);
  begin
    case ax of
      0: begin x0 := v0; x1 := v1; end;
      1: begin y0 := v0; y1 := v1; end;
    else begin z0 := v0; z1 := v1; end;
    end;
  end;

begin
  qmins := b.mins; qmaxs := b.maxs;
  // Widen the query slab a hair on the side we're probing so leaves whose
  // boundary sits exactly at `dist` are found by CollectEmptyRects's
  // overlap test.
  if sign > 0 then begin qmins[axis] := dist; qmaxs[axis] := dist + 1.0; end
  else begin qmaxs[axis] := dist; qmins[axis] := dist - 1.0; end;

  rectCount := 0;
  CollectEmptyRects(otherRef, qmins, qmaxs, axis, rects, rectCount);

  case axis of
    0: begin uAxis := 1; vAxis := 2; end;
    1: begin uAxis := 0; vAxis := 2; end;
  else uAxis := 0; vAxis := 1;
  end;

  for i := 0 to rectCount - 1 do
  begin
    SetAxisCoord(axis, dist, dist);
    SetAxisCoord(uAxis, rects[i].umin, rects[i].umax);
    SetAxisCoord(vAxis, rects[i].vmin, rects[i].vmax);
    EmitFace(faceOrientation, side, planenum, b.texture[faceOrientation], x0, x1, y0, y1, z0, z1, rects[i].leaf);
  end;
end;

function VMin(const a, b: vec3_t): vec3_t;
var i: Integer;
begin
  for i := 0 to 2 do if a[i] < b[i] then Result[i] := a[i] else Result[i] := b[i];
end;

function VMax(const a, b: vec3_t): vec3_t;
var i: Integer;
begin
  for i := 0 to 2 do if a[i] > b[i] then Result[i] := a[i] else Result[i] := b[i];
end;

function AllocLeaf(solid: Boolean; const mins, maxs: vec3_t; const covering: array of Integer): Integer;
var
  leafIdx, i: Integer;
  lf: dleaf_t;
begin
  leafIdx := GNextLeaf;
  Inc(GNextLeaf);
  if leafIdx > High(GLeafs) then
  begin
    SetLength(GLeafs, leafIdx + 1);
    SetLength(GLeafCovering, leafIdx + 1);
    SetLength(GLeafFaces, leafIdx + 1);
  end;

  FillChar(lf, SizeOf(lf), 0);
  if solid then
  begin
    lf.contents := CONTENTS_SOLID;
    lf.cluster := -1;
    SetLength(GLeafCovering[leafIdx], Length(covering));
    for i := 0 to High(covering) do
      GLeafCovering[leafIdx][i] := covering[i];
  end
  else
  begin
    lf.contents := 0;
    lf.cluster := GNumClusters;
    Inc(GNumClusters);
  end;
  lf.area := 0;
  for i := 0 to 2 do
  begin
    lf.mins[i] := Trunc(mins[i]);
    lf.maxs[i] := Trunc(maxs[i]);
  end;
  GLeafs[leafIdx] := lf;
  Result := -1 - leafIdx;
end;

// Returns True and fills `covering` with every brush in `active` whose
// bounds fully contain [mins,maxs] on all 3 axes.
function FindFullyCovering(const active: array of Integer; const mins, maxs: vec3_t;
  out covering: array of Integer; out coveringCount: Integer): Boolean;
var
  i, b: Integer;
begin
  coveringCount := 0;
  for i := 0 to High(active) do
  begin
    b := active[i];
    if FLessEq(GBrushes[b].mins[0], mins[0]) and FLessEq(GBrushes[b].mins[1], mins[1]) and FLessEq(GBrushes[b].mins[2], mins[2]) and
       FLessEq(maxs[0], GBrushes[b].maxs[0]) and FLessEq(maxs[1], GBrushes[b].maxs[1]) and FLessEq(maxs[2], GBrushes[b].maxs[2]) then
    begin
      if coveringCount <= High(covering) then
      begin
        covering[coveringCount] := b;
        Inc(coveringCount);
      end;
    end;
  end;
  Result := coveringCount > 0;
end;

function BuildTreeRec(const active: array of Integer; const mins, maxs: vec3_t; depth: Integer): Integer;
var
  covering: array[0..255] of Integer;
  coveringCount, i, b, axis: Integer;
  bestAxis, bestImbalance: Integer;
  bestDist: Single;
  haveCandidate: Boolean;
  frontCount, backCount, imbalance: Integer;
  frontList, backList: array of Integer;
  frontMins, frontMaxs, backMins, backMaxs: vec3_t;
  frontRef, backRef: Integer;
  node: dnode_t;
  planenum: Integer;
  d: Single;
begin
  if Length(active) = 0 then
  begin
    Result := AllocLeaf(False, mins, maxs, []);
    Exit;
  end;

  if FindFullyCovering(active, mins, maxs, covering, coveringCount) then
  begin
    SetLength(frontList, coveringCount);
    for i := 0 to coveringCount - 1 do frontList[i] := covering[i];
    Result := AllocLeaf(True, mins, maxs, frontList);
    Exit;
  end;

  if depth > 200 then
  begin
    // Bail out of degenerate input rather than recurse forever - treat it
    // as solid so collision doesn't let the player fall through.
    SetLength(frontList, Length(active));
    for i := 0 to High(active) do frontList[i] := active[i];
    Result := AllocLeaf(True, mins, maxs, frontList);
    Exit;
  end;

  // Pick the candidate (axis,dist) - a brush boundary strictly interior to
  // [mins,maxs] - that most evenly splits `active` front/back.
  haveCandidate := False;
  bestAxis := 0; bestDist := 0; bestImbalance := MaxInt;

  for axis := 0 to 2 do
    for i := 0 to High(active) do
    begin
      b := active[i];
      d := GBrushes[b].mins[axis];
      if (d > mins[axis] + kEps) and (d < maxs[axis] - kEps) then
      begin
        frontCount := 0; backCount := 0;
        for b := 0 to High(active) do
        begin
          if GBrushes[active[b]].maxs[axis] > d + kEps then Inc(frontCount);
          if GBrushes[active[b]].mins[axis] < d - kEps then Inc(backCount);
        end;
        imbalance := Abs(frontCount - backCount);
        if (not haveCandidate) or (imbalance < bestImbalance) then
        begin
          haveCandidate := True;
          bestAxis := axis; bestDist := d; bestImbalance := imbalance;
        end;
      end;
      d := GBrushes[b].maxs[axis];
      if (d > mins[axis] + kEps) and (d < maxs[axis] - kEps) then
      begin
        frontCount := 0; backCount := 0;
        for b := 0 to High(active) do
        begin
          if GBrushes[active[b]].maxs[axis] > d + kEps then Inc(frontCount);
          if GBrushes[active[b]].mins[axis] < d - kEps then Inc(backCount);
        end;
        imbalance := Abs(frontCount - backCount);
        if (not haveCandidate) or (imbalance < bestImbalance) then
        begin
          haveCandidate := True;
          bestAxis := axis; bestDist := d; bestImbalance := imbalance;
        end;
      end;
    end;

  if not haveCandidate then
  begin
    // No split plane left but the region isn't fully covered or fully
    // empty either - fall back to solid rather than guess wrong.
    SetLength(frontList, Length(active));
    for i := 0 to High(active) do frontList[i] := active[i];
    Result := AllocLeaf(True, mins, maxs, frontList);
    Exit;
  end;

  SetLength(frontList, 0); SetLength(backList, 0);
  for i := 0 to High(active) do
  begin
    b := active[i];
    if GBrushes[b].maxs[bestAxis] > bestDist + kEps then
    begin
      SetLength(frontList, Length(frontList) + 1);
      frontList[High(frontList)] := b;
    end;
    if GBrushes[b].mins[bestAxis] < bestDist - kEps then
    begin
      SetLength(backList, Length(backList) + 1);
      backList[High(backList)] := b;
    end;
  end;

  frontMins := mins; frontMaxs := maxs; frontMins[bestAxis] := bestDist;
  backMins := mins; backMaxs := maxs; backMaxs[bestAxis] := bestDist;

  frontRef := BuildTreeRec(frontList, frontMins, frontMaxs, depth + 1);
  backRef := BuildTreeRec(backList, backMins, backMaxs, depth + 1);

  planenum := FindOrAddPlane(bestAxis, bestDist);

  // A back-list brush's "+" face is drawable wherever the front side is
  // empty there; a front-list brush's "-" face is drawable wherever the
  // back side is empty. ("+face" orientation = axis*2, "-face" = axis*2+1.)
  for i := 0 to High(backList) do
  begin
    b := backList[i];
    if FEq(GBrushes[b].maxs[bestAxis], bestDist) then
      EmitBrushFaceAt(GBrushes[b], bestAxis * 2, 1, bestAxis, bestDist, frontRef, 0, planenum);
  end;
  for i := 0 to High(frontList) do
  begin
    b := frontList[i];
    if FEq(GBrushes[b].mins[bestAxis], bestDist) then
      EmitBrushFaceAt(GBrushes[b], bestAxis * 2 + 1, -1, bestAxis, bestDist, backRef, 1, planenum);
  end;

  FillChar(node, SizeOf(node), 0);
  node.planenum := planenum;
  node.children[0] := frontRef;
  node.children[1] := backRef;
  for i := 0 to 2 do
  begin
    node.mins[i] := Trunc(mins[i]);
    node.maxs[i] := Trunc(maxs[i]);
  end;
  SetLength(GNodes, Length(GNodes) + 1);
  GNodes[High(GNodes)] := node;
  Result := High(GNodes);
end;

const
  // Pad the root bounds past the brushes' own extent so there's empty
  // space outside the building too - otherwise outward-facing faces
  // (floor underside, wall tops/outsides) never get an empty leaf to
  // border and just don't render.
  kWorldMargin: Single = 64.0;

function BuildBSPTree(const brushes: array of TQBrush; out tree: TQBuiltTree; out errorMsg: string): Boolean;
var
  i, b: Integer;
  active: array of Integer;
  worldMins, worldMaxs: vec3_t;
  rootMins, rootMaxs: vec3_t;
  rootRef: Integer;
  dummyCovering: array of Integer;
begin
  Result := False;
  errorMsg := '';

  if Length(brushes) = 0 then
  begin
    errorMsg := 'no brushes to compile';
    Exit;
  end;

  SetLength(GBrushes, Length(brushes));
  for i := 0 to High(brushes) do GBrushes[i] := brushes[i];

  SetLength(GPlanes, 0);
  SetLength(GNodes, 0);
  SetLength(GLeafs, 0);
  SetLength(GLeafCovering, 0);
  SetLength(GLeafFaces, 0);
  SetLength(GFaces, 0);
  SetLength(GTexinfos, 0);
  SetLength(GVertices, 0);
  GNumClusters := 0;
  GNextLeaf := 0;

  // Leaf 0 is never referenced by the tree but the loader insists it
  // exists and is solid, so just pre-allocate a dummy one.
  SetLength(dummyCovering, 0);
  worldMins := GBrushes[0].mins; worldMaxs := GBrushes[0].maxs;
  AllocLeaf(True, worldMins, worldMaxs, dummyCovering);

  worldMins := GBrushes[0].mins;
  worldMaxs := GBrushes[0].maxs;
  for b := 1 to High(GBrushes) do
  begin
    worldMins := VMin(worldMins, GBrushes[b].mins);
    worldMaxs := VMax(worldMaxs, GBrushes[b].maxs);
  end;

  SetLength(active, Length(GBrushes));
  for i := 0 to High(GBrushes) do active[i] := i;

  for i := 0 to 2 do
  begin
    rootMins[i] := worldMins[i] - kWorldMargin;
    rootMaxs[i] := worldMaxs[i] + kWorldMargin;
  end;
  rootRef := BuildTreeRec(active, rootMins, rootMaxs, 0);

  if rootRef < 0 then
  begin
    errorMsg := 'map compiles to a single leaf (no real split) - need at least one solid/empty boundary';
    Exit;
  end;

  tree.planes := GPlanes;
  tree.nodes := GNodes;
  tree.leafs := GLeafs;
  tree.faces := GFaces;
  tree.texinfos := GTexinfos;
  tree.vertices := GVertices;
  tree.leafFaceLists := GLeafFaces;

  SetLength(tree.brushSidePlanes, Length(GBrushes));
  SetLength(tree.brushSideTexinfo, Length(GBrushes));
  for b := 0 to High(GBrushes) do
    for i := 0 to 5 do
    begin
      case i of
        FacePosX: tree.brushSidePlanes[b][i] := FindOrAddPlane(0, GBrushes[b].maxs[0]);
        FaceNegX: tree.brushSidePlanes[b][i] := FindOrAddPlane(0, GBrushes[b].mins[0]);
        FacePosY: tree.brushSidePlanes[b][i] := FindOrAddPlane(1, GBrushes[b].maxs[1]);
        FaceNegY: tree.brushSidePlanes[b][i] := FindOrAddPlane(1, GBrushes[b].mins[1]);
        FacePosZ: tree.brushSidePlanes[b][i] := FindOrAddPlane(2, GBrushes[b].maxs[2]);
      else
        tree.brushSidePlanes[b][i] := FindOrAddPlane(2, GBrushes[b].mins[2]);
      end;
      if GBrushes[b].texture[i] <> '' then
        tree.brushSideTexinfo[b][i] := FindOrAddTexinfo(i, GBrushes[b].texture[i])
      else
        tree.brushSideTexinfo[b][i] := -1;
    end;
  tree.planes := GPlanes; // FindOrAddPlane above may have grown it further

  SetLength(tree.leafBrushLists, Length(GLeafCovering));
  for i := 0 to High(GLeafCovering) do
    tree.leafBrushLists[i] := GLeafCovering[i];

  tree.headnode := rootRef;
  tree.numClusters := GNumClusters;
  tree.worldMins := worldMins;
  tree.worldMaxs := worldMaxs;

  Result := True;
end;

end.
