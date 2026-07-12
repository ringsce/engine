unit r_sprite;

{ Sprite (.sp2) entity rendering for the software renderer.

  Referenced by game/ref_soft/r_main.pas (R_DrawEntitiesOnList, via
  currentmodel^._type = mod_sprite) but never committed to this tree by the
  original 2002 port - the old Projects/ref_soft.dpr listed it
  ('r_sprite in '..\ref_soft\r_sprite.pas') yet the file itself didn't exist.

  Quake2 sprites are always camera-facing billboards (unlike Quake1's
  multiple SPR_* orientation modes) sized/anchored by each frame's
  width/height/origin_x/origin_y, sized in pixels. Mod_LoadSpriteModel
  (r_model.pas) already loads each frame's image into model_t.skins[i], so
  drawing just needs to build a quad and hand it to the existing textured
  polygon clipper/rasterizer (r_poly.pas's r_polydesc/R_ClipAndDrawPoly). }

{$mode delphi}{$H+}

interface

uses
  q_shared,
  qfiles,
  ref,
  r_local,
  r_model;

procedure R_DrawSprite; cdecl;

implementation

uses
  r_main,
  r_bsp_c,
  r_poly;

procedure R_DrawSprite; cdecl;
var
  psprite: dsprite_p;
  pframe: dsprframe_p;
  frame_idx: Integer;
  image: image_p;
  left, right, up, down: Single;
  corners: array[0..3] of vec3_t;
  pv: vec5_p;
  i: Integer;
begin
  psprite := dsprite_p(currentmodel^.extradata);
  if (psprite^.numframes <= 0) then
    Exit;

  frame_idx := currententity^.frame mod psprite^.numframes;
  if (frame_idx < 0) then
    Inc(frame_idx, psprite^.numframes);

  pframe := @dsprframe_a(@psprite^.frames)^[frame_idx];
  image := currentmodel^.skins[frame_idx];
  if (image = nil) then
    Exit;

  // quad extents in pixels, anchored at the frame's hotspot (origin_x/y)
  left := -pframe^.origin_x;
  right := pframe^.width - pframe^.origin_x;
  up := pframe^.origin_y;
  down := pframe^.origin_y - pframe^.height;

  // camera-facing billboard: build the 4 world-space corners from the
  // current view's up/right vectors (r_main.pas's vup/vright)
  VectorMA(r_entorigin, up, vup, corners[0]);
  VectorMA(corners[0], left, vright, corners[0]);

  VectorMA(r_entorigin, up, vup, corners[1]);
  VectorMA(corners[1], right, vright, corners[1]);

  VectorMA(r_entorigin, down, vup, corners[2]);
  VectorMA(corners[2], right, vright, corners[2]);

  VectorMA(r_entorigin, down, vup, corners[3]);
  VectorMA(corners[3], left, vright, corners[3]);

  // write the quad into r_poly's scratch vertex buffer (the same convention
  // R_BuildPolygonFromSurface uses) with s/t in pixel space, consistent
  // with s_offset/t_offset below (DotProduct(corner, vright) + s_offset ==
  // the corner's "right" pixel offset, and likewise for up/t)
  pv := @r_clip_verts[0][0];
  for i := 0 to 3 do
  begin
    VectorCopy(corners[i], vec3_p(@vec5_arrp(pv)^[i])^);
  end;
  vec5_arrp(pv)^[0][3] := left + pframe^.origin_x;   // s
  vec5_arrp(pv)^[0][4] := 0;                         // t
  vec5_arrp(pv)^[1][3] := right + pframe^.origin_x;
  vec5_arrp(pv)^[1][4] := 0;
  vec5_arrp(pv)^[2][3] := right + pframe^.origin_x;
  vec5_arrp(pv)^[2][4] := pframe^.height;
  vec5_arrp(pv)^[3][3] := left + pframe^.origin_x;
  vec5_arrp(pv)^[3][4] := pframe^.height;

  r_polydesc.nump := 4;
  r_polydesc.pverts := emitpoint_p(pv);
  r_polydesc.pixels := image^.pixels[0];
  r_polydesc.pixel_width := image^.width;
  r_polydesc.pixel_height := image^.height;

  // r_polydesc.vright/vup double as the texture s/t basis vectors (see
  // R_PolygonCalculateGradients). Image t increases downward while vup
  // points up, so the t-axis basis is the negated up vector; s matches
  // vright directly since both increase left-to-right.
  VectorCopy(vright, r_polydesc.vright);
  VectorScale(vup, -1, r_polydesc.vup);
  VectorCopy(vpn, r_polydesc.vpn);
  VectorCopy(r_origin, vec3_p(@r_polydesc.viewer_position)^);

  r_polydesc.dist := DotProduct(r_polydesc.vpn, corners[0]);
  r_polydesc.s_offset := pframe^.origin_x - DotProduct(r_entorigin, vright);
  r_polydesc.t_offset := pframe^.origin_y + DotProduct(r_entorigin, vup);

  if (currententity^.flags and RF_TRANSLUCENT) <> 0 then
    R_ClipAndDrawPoly(currententity^.alpha, 0, True)
  else
    R_ClipAndDrawPoly(1.0, 0, True);
end;

end.
