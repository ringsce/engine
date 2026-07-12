unit r_scana;
{----------------------------------------------------------------------------}
{                                                                            }
{ File(s): r_scana.asm                                                       }
{                                                                            }
{ Initial conversion by : CodeFusion (michael@skovslund.dk)                  }
{ Initial conversion on : 16-July-2002                                       }
{                                                                            }
{ This File contains part of convertion of Quake2 source to ObjectPascal.    }
{ More information about this project can be found at:                       }
{ http://www.sulaco.co.za/quake2/                                            }
{                                                                            }
{ Copyright (C) 1997-2001 Id Software, Inc.                                  }
{                                                                            }
{ This program is free software; you can redistribute it and/or              }
{ modify it under the terms of the GNU General Public License                }
{ as published by the Free Software Foundation; either version 2             }
{ of the License, or (at your option) any later version.                     }
{                                                                            }
{ This program is distributed in the hope that it will be useful,            }
{ but WITHOUT ANY WARRANTY; without even the implied warranty of             }
{ MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.                       }
{                                                                            }
{ See the GNU General Public License for more details.                       }
{                                                                            }
{----------------------------------------------------------------------------}
{ Updated on :                                                               }
{ Updated by :                                                               }
{                                                                            }
{----------------------------------------------------------------------------}
{ * Still dependent (to compile correctly) on:                               }
{  r_local,                                                                  }
{  r_main,                                                                   }
{  cvar,                                                                     }
{  r_model,                                                                  }
{----------------------------------------------------------------------------}
{  These variables has been moved from r_scan.pas to this one because        }
{  otherwise we would have had circular references.                          }
{                                                                            }
{  As r_scan.pas has not been created yet, the one who creates it MUST remove}
{  the variables below from the declaration part as it is implemented here.  }
{                                                                            }
{  r_turb_pbase      : PByte;                                                }
{  r_turb_pdest      : PByte;                                                }
{  r_turb_s          : fixed16_t;                                            }
{  r_turb_t          : fixed16_t;                                            }
{  r_turb_sstep      : fixed16_t;                                            }
{  r_turb_tstep      : fixed16_t;                                            }
{  r_turb_turb       : PInteger;                                             }
{  r_turb_spancount  : Integer;                                              }
{                                                                            }
{----------------------------------------------------------------------------}
{ * TODO:                                                                    }
{----------------------------------------------------------------------------}

interface

uses
  SysUtils,
  DelphiTypes,
  qasm_inc,
  d_if_inc;

type
  fixed16_t = Integer;

var
  r_turb_pbase: PByte;
  r_turb_pdest: PByte;

  r_turb_s: fixed16_t;
  r_turb_t: fixed16_t;
  r_turb_sstep: fixed16_t;
  r_turb_tstep: fixed16_t;

  r_turb_turb: PInteger;
  r_turb_spancount: Integer;

procedure D_DrawTurbulent8Span;

implementation

{ Portable rewrite of the x86 asm above. Quake's classic water-warp: each
  scanline pixel's source texel is displaced by a sine-table lookup, cross-
  modulated (the S coordinate is warped using a table indexed by T, and vice
  versa) to produce the swirling effect. }
procedure D_DrawTurbulent8Span;
var
  s, t: fixed16_t;
  spancount: Integer;
  dest, base: PByte;
  turbTab: PIntegerArray;
  sIdx, tIdx: Integer;
  sWarped, tWarped: Integer;
  texOffset: Integer;
begin
  s := r_turb_s;
  t := r_turb_t;
  dest := r_turb_pdest;
  spancount := r_turb_spancount;
  turbTab := PIntegerArray(r_turb_turb);
  base := r_turb_pbase;

  repeat
    tIdx := SarLongint(t, 16) and (CYCLE - 1);
    sIdx := SarLongint(s, 16) and (CYCLE - 1);

    sWarped := SarLongint(turbTab^[tIdx] + s, 16) and (TURB_TEX_SIZE - 1);
    tWarped := SarLongint(turbTab^[sIdx] + t, 16) and (TURB_TEX_SIZE - 1);

    texOffset := tWarped * TURB_TEX_SIZE + sWarped;
    dest^ := PByteArray(base)^[texOffset];

    Inc(dest);
    Inc(s, r_turb_sstep);
    Inc(t, r_turb_tstep);
    Dec(spancount);
  until spancount = 0;

  r_turb_pdest := dest;
end;

end.
