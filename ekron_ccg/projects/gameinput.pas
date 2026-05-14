unit GameInput;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, SDL2, SDL2_TTF,
  CardEngine, SDLEffects;

type
  TButton = record
    Name: string;
    X, Y, Width, Height: Integer;
    Enabled: Boolean;
    Visible: Boolean;
  end;

  { TGameRenderer }
  TGameRenderer = class
  private
    FRenderer: PSDL_Renderer;
    FFont: PTTF_Font;
    FCardBack: PSDL_Texture;
    FEffects: TSDLEffects;

    // Game state
    FDeckPile: TCardPile;
    FPlayerPile: TCardPile;
    FDealerPile: TCardPile;
    FGameOver: Boolean;
    FMessage: string;

    // UI Elements
    FButtons: array of TButton;
    FHitButton: Integer;
    FStandButton: Integer;
    FNewGameButton: Integer;

    procedure InitializeButtons;
    procedure RenderButton(const Button: TButton);
    procedure RenderCard(Card: TCard; X, Y: Integer);
    procedure RenderPile(Pile: TCardPile; X, Y: Integer; const Label_: string);
    procedure RenderMessage;
  public
    constructor Create(renderer: PSDL_Renderer; font: PTTF_Font; cardBack: PSDL_Texture);
    destructor Destroy; override;

    procedure Render;
    procedure Update(DeltaTime: Double);

    // State management
    procedure SetGameState(DeckPile, PlayerPile, DealerPile: TCardPile;
                          GameOver: Boolean; const Message: string);
    procedure UpdateButtons(HitEnabled, StandEnabled: Boolean);

    // Input handling
    function GetButtonAt(X, Y: Integer): string;

    property Effects: TSDLEffects read FEffects;
  end;

implementation

const
  BUTTON_WIDTH = 120;
  BUTTON_HEIGHT = 40;
  BUTTON_SPACING = 10;
  CARD_WIDTH = 60;
  CARD_HEIGHT = 90;
  CARD_OVERLAP = 20;

constructor TGameRenderer.Create(renderer: PSDL_Renderer; font: PTTF_Font; cardBack: PSDL_Texture);
begin
  inherited Create;
  FRenderer := renderer;
  FFont := font;
  FCardBack := cardBack;
  FEffects := TSDLEffects.Create;
  FGameOver := True;
  FMessage := 'Click New Game to start';

  InitializeButtons;
end;

destructor TGameRenderer.Destroy;
begin
  FEffects.Free;
  inherited Destroy;
end;

procedure TGameRenderer.InitializeButtons;
var
  startX, startY: Integer;
begin
  SetLength(FButtons, 3);

  // Center buttons at bottom of screen
  startX := 400 - ((BUTTON_WIDTH * 3 + BUTTON_SPACING * 2) div 2);
  startY := 550;

  // New Game button
  FNewGameButton := 0;
  FButtons[FNewGameButton].Name := 'NewGame';
  FButtons[FNewGameButton].X := startX;
  FButtons[FNewGameButton].Y := startY;
  FButtons[FNewGameButton].Width := BUTTON_WIDTH;
  FButtons[FNewGameButton].Height := BUTTON_HEIGHT;
  FButtons[FNewGameButton].Enabled := True;
  FButtons[FNewGameButton].Visible := True;

  // Hit button
  FHitButton := 1;
  FButtons[FHitButton].Name := 'Hit';
  FButtons[FHitButton].X := startX + BUTTON_WIDTH + BUTTON_SPACING;
  FButtons[FHitButton].Y := startY;
  FButtons[FHitButton].Width := BUTTON_WIDTH;
  FButtons[FHitButton].Height := BUTTON_HEIGHT;
  FButtons[FHitButton].Enabled := False;
  FButtons[FHitButton].Visible := True;

  // Stand button
  FStandButton := 2;
  FButtons[FStandButton].Name := 'Stand';
  FButtons[FStandButton].X := startX + (BUTTON_WIDTH + BUTTON_SPACING) * 2;
  FButtons[FStandButton].Y := startY;
  FButtons[FStandButton].Width := BUTTON_WIDTH;
  FButtons[FStandButton].Height := BUTTON_HEIGHT;
  FButtons[FStandButton].Enabled := False;
  FButtons[FStandButton].Visible := True;
end;

procedure TGameRenderer.SetGameState(DeckPile, PlayerPile, DealerPile: TCardPile;
                                     GameOver: Boolean; const Message: string);
begin
  FDeckPile := DeckPile;
  FPlayerPile := PlayerPile;
  FDealerPile := DealerPile;
  FGameOver := GameOver;
  FMessage := Message;
end;

procedure TGameRenderer.UpdateButtons(HitEnabled, StandEnabled: Boolean);
begin
  FButtons[FHitButton].Enabled := HitEnabled;
  FButtons[FStandButton].Enabled := StandEnabled;
end;

function TGameRenderer.GetButtonAt(X, Y: Integer): string;
var
  i: Integer;
  btn: TButton;
begin
  Result := '';

  for i := 0 to High(FButtons) do
  begin
    btn := FButtons[i];
    if btn.Visible and btn.Enabled and
       (X >= btn.X) and (X <= btn.X + btn.Width) and
       (Y >= btn.Y) and (Y <= btn.Y + btn.Height) then
    begin
      Result := btn.Name;
      Exit;
    end;
  end;
end;

procedure TGameRenderer.RenderButton(const Button: TButton);
var
  rect: TSDL_Rect;
  surface: PSDL_Surface;
  texture: PSDL_Texture;
  textRect: TSDL_Rect;
  color: TSDL_Color;
begin
  if not Button.Visible then Exit;

  rect.x := Button.X;
  rect.y := Button.Y;
  rect.w := Button.Width;
  rect.h := Button.Height;

  // Button background
  if Button.Enabled then
    SDL_SetRenderDrawColor(FRenderer, 0, 120, 215, 255)
  else
    SDL_SetRenderDrawColor(FRenderer, 100, 100, 100, 255);

  SDL_RenderFillRect(FRenderer, @rect);

  // Button border
  SDL_SetRenderDrawColor(FRenderer, 255, 255, 255, 255);
  SDL_RenderDrawRect(FRenderer, @rect);

  // Button text
  if FFont <> nil then
  begin
    color.r := 255; color.g := 255; color.b := 255; color.a := 255;
    surface := TTF_RenderUTF8_Blended(FFont, PChar(Button.Name), color);
    if surface <> nil then
    begin
      texture := SDL_CreateTextureFromSurface(FRenderer, surface);
      if texture <> nil then
      begin
        textRect.x := Button.X + (Button.Width - surface^.w) div 2;
        textRect.y := Button.Y + (Button.Height - surface^.h) div 2;
        textRect.w := surface^.w;
        textRect.h := surface^.h;
        SDL_RenderCopy(FRenderer, texture, nil, @textRect);
        SDL_DestroyTexture(texture);
      end;
      SDL_FreeSurface(surface);
    end;
  end;
end;

procedure TGameRenderer.RenderCard(Card: TCard; X, Y: Integer);
var
  rect: TSDL_Rect;
  surface: PSDL_Surface;
  texture: PSDL_Texture;
  textRect: TSDL_Rect;
  color: TSDL_Color;
  text: string;
begin
  rect.x := X;
  rect.y := Y;
  rect.w := CARD_WIDTH;
  rect.h := CARD_HEIGHT;

  if Card.FaceUp then
  begin
    // Card face - white background
    SDL_SetRenderDrawColor(FRenderer, 255, 255, 255, 255);
    SDL_RenderFillRect(FRenderer, @rect);

    // Card border
    SDL_SetRenderDrawColor(FRenderer, 0, 0, 0, 255);
    SDL_RenderDrawRect(FRenderer, @rect);

    // Card text
    if FFont <> nil then
    begin
      case Card.Suit of
        sHearts, sDiamonds: begin
          color.r := 255; color.g := 0; color.b := 0; color.a := 255;
        end;
        else begin
          color.r := 0; color.g := 0; color.b := 0; color.a := 255;
        end;
      end;

      // Build short display string from rank and suit symbols
      case Card.Rank of
        r2: text := '2';
        r3: text := '3';
        r4: text := '4';
        r5: text := '5';
        r6: text := '6';
        r7: text := '7';
        r8: text := '8';
        r9: text := '9';
        r10: text := '10';
        rJack: text := 'J';
        rQueen: text := 'Q';
        rKing: text := 'K';
        rAce: text := 'A';
      end;

      case Card.Suit of
        sHearts: text := text + '♥';
        sDiamonds: text := text + '♦';
        sClubs: text := text + '♣';
        sSpades: text := text + '♠';
      end;
//text := Card.GetDisplayString;
      surface := TTF_RenderUTF8_Blended(FFont, PChar(text), color);
      if surface <> nil then
      begin
        texture := SDL_CreateTextureFromSurface(FRenderer, surface);
        if texture <> nil then
        begin
          textRect.x := X + (CARD_WIDTH - surface^.w) div 2;
          textRect.y := Y + (CARD_HEIGHT - surface^.h) div 2;
          textRect.w := surface^.w;
          textRect.h := surface^.h;
          SDL_RenderCopy(FRenderer, texture, nil, @textRect);
          SDL_DestroyTexture(texture);
        end;
        SDL_FreeSurface(surface);
      end;
    end;
  end
  else
  begin
    // Card back
    if FCardBack <> nil then
      SDL_RenderCopy(FRenderer, FCardBack, nil, @rect)
    else
    begin
      SDL_SetRenderDrawColor(FRenderer, 0, 0, 128, 255);
      SDL_RenderFillRect(FRenderer, @rect);
      SDL_SetRenderDrawColor(FRenderer, 255, 255, 255, 255);
      SDL_RenderDrawRect(FRenderer, @rect);
    end;
  end;
end;

procedure TGameRenderer.RenderPile(Pile: TCardPile; X, Y: Integer; const Label_: string);
var
  i: Integer;
  surface: PSDL_Surface;
  texture: PSDL_Texture;
  textRect: TSDL_Rect;
  color: TSDL_Color;
  cardX: Integer;
begin
  // Render label
  if (FFont <> nil) and (Label_ <> '') then
  begin
    color.r := 255; color.g := 255; color.b := 255; color.a := 255;
    surface := TTF_RenderUTF8_Blended(FFont, PChar(Label_), color);
    if surface <> nil then
    begin
      texture := SDL_CreateTextureFromSurface(FRenderer, surface);
      if texture <> nil then
      begin
        textRect.x := X;
        textRect.y := Y - 25;
        textRect.w := surface^.w;
        textRect.h := surface^.h;
        SDL_RenderCopy(FRenderer, texture, nil, @textRect);
        SDL_DestroyTexture(texture);
      end;
      SDL_FreeSurface(surface);
    end;
  end;

  // Render cards
  if Pile <> nil then
  begin
    cardX := X;
    for i := 0 to Pile.Count - 1 do
    begin
      RenderCard(Pile.Cards[i], cardX, Y);
      cardX := cardX + CARD_OVERLAP;
    end;
  end;
end;

procedure TGameRenderer.RenderMessage;
var
  surface: PSDL_Surface;
  texture: PSDL_Texture;
  textRect: TSDL_Rect;
  color: TSDL_Color;
begin
  if (FFont <> nil) and (FMessage <> '') then
  begin
    color.r := 255; color.g := 255; color.b := 255; color.a := 255;
    surface := TTF_RenderUTF8_Blended(FFont, PChar(FMessage), color);
    if surface <> nil then
    begin
      texture := SDL_CreateTextureFromSurface(FRenderer, surface);
      if texture <> nil then
      begin
        textRect.x := 400 - (surface^.w div 2);
        textRect.y := 300;
        textRect.w := surface^.w;
        textRect.h := surface^.h;
        SDL_RenderCopy(FRenderer, texture, nil, @textRect);
        SDL_DestroyTexture(texture);
      end;
      SDL_FreeSurface(surface);
    end;
  end;
end;

procedure TGameRenderer.Render;
var
  i: Integer;
begin
  // Clear screen
  SDL_SetRenderDrawColor(FRenderer, 0, 100, 0, 255);
  SDL_RenderClear(FRenderer);

  // Render piles
  if FDealerPile <> nil then
    RenderPile(FDealerPile, 50, 50, 'Dealer');

  if FPlayerPile <> nil then
    RenderPile(FPlayerPile, 50, 350, 'Player');

  if FDeckPile <> nil then
    RenderPile(FDeckPile, 650, 200, 'Deck');

  // Render message
  RenderMessage;

  // Render buttons
  for i := 0 to High(FButtons) do
    RenderButton(FButtons[i]);

  // Render effects
  //FEffects.Render;

  SDL_RenderPresent(FRenderer);
end;

procedure TGameRenderer.Update(DeltaTime: Double);
begin
  FEffects.Update(DeltaTime);
end;

end.
