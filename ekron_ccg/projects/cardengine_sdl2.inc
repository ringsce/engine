{ SDL2-specific implementation for CardEngine }
{ This file is included only when USE_SDL2 is defined }

{ Helper: create texture filled with color }
function CreateSolidTexture(ARenderer: PSDL_Renderer; AWidth, AHeight: Integer; Color: TSDL_Color): PSDL_Texture;
var
  surf: PSDL_Surface;
begin
  Result := nil;
  surf := SDL_CreateRGBSurface(0, AWidth, AHeight, 32,
                               $00FF0000, $0000FF00, $000000FF, $FF000000);
  if surf = nil then Exit;
  
  SDL_FillRect(surf, nil, SDL_MapRGBA(surf^.format, Color.r, Color.g, Color.b, Color.a));
  Result := SDL_CreateTextureFromSurface(ARenderer, surf);
  SDL_FreeSurface(surf);
end;

{ Create a simple back texture (navy with an X) }
function CreateBackTexture(ARenderer: PSDL_Renderer; AWidth, AHeight: Integer): PSDL_Texture;
var
  tex: PSDL_Texture;
  oldTarget: PSDL_Texture;
  drawRect: TSDL_Rect;
  colorNavy, colorWhite: TSDL_Color;
begin
  Result := nil;
  colorNavy.r := 0; colorNavy.g := 0; colorNavy.b := 128; colorNavy.a := 255;
  colorWhite.r := 255; colorWhite.g := 255; colorWhite.b := 255; colorWhite.a := 255;

  tex := SDL_CreateTexture(ARenderer, SDL_PIXELFORMAT_RGBA8888, SDL_TEXTUREACCESS_TARGET, AWidth, AHeight);
  if tex = nil then Exit;

  oldTarget := SDL_GetRenderTarget(ARenderer);
  SDL_SetRenderTarget(ARenderer, tex);

  SDL_SetRenderDrawColor(ARenderer, colorNavy.r, colorNavy.g, colorNavy.b, colorNavy.a);
  drawRect.x := 0; drawRect.y := 0; drawRect.w := AWidth; drawRect.h := AHeight;
  SDL_RenderFillRect(ARenderer, @drawRect);

  SDL_SetRenderDrawColor(ARenderer, colorWhite.r, colorWhite.g, colorWhite.b, colorWhite.a);
  SDL_RenderDrawLine(ARenderer, 10, 10, AWidth - 10, AHeight - 10);
  SDL_RenderDrawLine(ARenderer, AWidth - 10, 10, 10, AHeight - 10);

  SDL_SetRenderTarget(ARenderer, oldTarget);
  Result := tex;
end;

{ Helper: create texture with rank and suit using TTF }
function CreateCardFaceTexture(ARenderer: PSDL_Renderer; AFont: PTTF_Font; ASuit: TSuit; ARank: TRank; AWidth, AHeight: Integer): PSDL_Texture;
var
  surfaceRank, surfaceSuit: PSDL_Surface;
  tex: PSDL_Texture;
  white: TSDL_Color;
  sr, ss: PSDL_Texture;
  tmpTexture: PSDL_Texture;
  rRect, sRect: TSDL_Rect;
begin
  Result := nil;
  if AFont = nil then Exit;

  white.r := 255; white.g := 255; white.b := 255; white.a := 255;

  surfaceRank := TTF_RenderUTF8_Blended(AFont, PAnsiChar(AnsiString(RankSymbols[ARank])), white);
  surfaceSuit := TTF_RenderUTF8_Blended(AFont, PAnsiChar(AnsiString(SuitSymbols[ASuit])), white);

  if (surfaceRank = nil) or (surfaceSuit = nil) then
  begin
    if surfaceRank <> nil then SDL_FreeSurface(surfaceRank);
    if surfaceSuit <> nil then SDL_FreeSurface(surfaceSuit);
    Exit;
  end;

  tex := SDL_CreateTexture(ARenderer, SDL_PIXELFORMAT_RGBA8888, SDL_TEXTUREACCESS_TARGET, AWidth, AHeight);
  if tex = nil then
  begin
    SDL_FreeSurface(surfaceRank);
    SDL_FreeSurface(surfaceSuit);
    Exit;
  end;

  tmpTexture := SDL_GetRenderTarget(ARenderer);
  SDL_SetRenderTarget(ARenderer, tex);

  SDL_SetRenderDrawColor(ARenderer, 255, 255, 255, 255);
  SDL_RenderClear(ARenderer);

  sr := SDL_CreateTextureFromSurface(ARenderer, surfaceRank);
  ss := SDL_CreateTextureFromSurface(ARenderer, surfaceSuit);

  rRect.x := 5; rRect.y := 5; rRect.w := surfaceRank^.w; rRect.h := surfaceRank^.h;
  SDL_RenderCopy(ARenderer, sr, nil, @rRect);

  sRect.x := 5; sRect.y := 5 + surfaceRank^.h + 2; sRect.w := surfaceSuit^.w; sRect.h := surfaceSuit^.h;
  SDL_RenderCopy(ARenderer, ss, nil, @sRect);

  rRect.x := AWidth - surfaceRank^.w - 5; rRect.y := AHeight - surfaceRank^.h - 18;
  SDL_RenderCopy(ARenderer, sr, nil, @rRect);

  sRect.x := AWidth - surfaceSuit^.w - 5; sRect.y := AHeight - surfaceSuit^.h - 5;
  SDL_RenderCopy(ARenderer, ss, nil, @sRect);

  rRect.x := (AWidth div 2) - surfaceSuit^.w; rRect.y := (AHeight div 2) - surfaceSuit^.h;
  rRect.w := surfaceSuit^.w * 2; rRect.h := surfaceSuit^.h * 2;
  SDL_RenderCopy(ARenderer, ss, nil, @rRect);

  SDL_DestroyTexture(sr);
  SDL_DestroyTexture(ss);
  SDL_FreeSurface(surfaceRank);
  SDL_FreeSurface(surfaceSuit);
  SDL_SetRenderTarget(ARenderer, tmpTexture);

  Result := tex;
end;

{ TCard SDL2 methods }

procedure TCard.EnsureTextures(ARenderer: PSDL_Renderer; AFont: PTTF_Font; ABackTexture: PSDL_Texture);
var
  placeholder: TSDL_Color;
begin
  if FTexture = nil then
    FTexture := CreateCardFaceTexture(ARenderer, AFont, FSuit, FRank, FWidth, FHeight);

  if FTexture = nil then
  begin
    placeholder.r := 200; placeholder.g := 200; placeholder.b := 200; placeholder.a := 255;
    FTexture := CreateSolidTexture(ARenderer, FWidth, FHeight, placeholder);
  end;

  FBackTexture := ABackTexture;
end;

procedure TCard.Render(ARenderer: PSDL_Renderer; AX, AY: Integer);
var
  dst: TSDL_Rect;
  tex: PSDL_Texture;
begin
  dst.x := AX; dst.y := AY; dst.w := FWidth; dst.h := FHeight;

  if FFaceUp then
    tex := FTexture
  else
    tex := FBackTexture;

  if tex <> nil then
    SDL_RenderCopy(ARenderer, tex, nil, @dst);
end;

{ TCardGameEngine SDL2 methods }

procedure TCardGameEngine.RenderCards;
var
  pile: TCardPile;
  card: TCard;
  i, x, y: Integer;
begin
  x := 10;
  for pile in FPiles do
  begin
    y := 10;
    for i := 0 to pile.Count - 1 do
    begin
      card := pile.Cards[i];
      card.EnsureTextures(FRenderer, FFont, FBackTexture);
      card.Render(FRenderer, x, y);
      y := y + CARD_OVERLAP;
    end;
    x := x + FCardWidth + 10;
  end;
end;