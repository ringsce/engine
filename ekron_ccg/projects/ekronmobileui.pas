unit EkronMobileUI;

{$mode objfpc}{$H+}

// USE_SDL3 is passed on the command line (-dUSE_SDL3) to select SDL3
// instead of SDL2; HAS_RENDERER gates the graphics code shared by both.
{$if not defined(USE_SDL3)}
  {$DEFINE USE_SDL2}
{$ifend}
{$DEFINE HAS_RENDERER}

interface

uses
  Classes, SysUtils,
  {$if defined(USE_SDL3)}
  SDL3, SDL3_ttf, SDL3Compat,
  {$ifend}
  {$if defined(USE_SDL2)}
  SDL2, SDL2_ttf,
  {$ifend}
  EkronGame, CardCatalog;

type
  // Touch gesture types
  TTouchGesture = (tgNone, tgTap, tgSwipeUp, tgSwipeDown, tgSwipeLeft, tgSwipeRight, tgLongPress);

  // UI Button for mobile
  TMobileButton = class
  private
    FX, FY, FWidth, FHeight: Integer;
    FText: string;
    FEnabled: Boolean;
    FVisible: Boolean;
    {$ifdef HAS_RENDERER}
    FTexture: PSDL_Texture;
    {$endif}
  public
    constructor Create(AX, AY, AWidth, AHeight: Integer; AText: string);
    destructor Destroy; override;

    function ContainsPoint(AX, AY: Integer): Boolean;
    {$ifdef HAS_RENDERER}
    procedure Render(ARenderer: PSDL_Renderer; AFont: PTTF_Font);
    procedure CreateTexture(ARenderer: PSDL_Renderer; AFont: PTTF_Font);
    {$endif}

    property X: Integer read FX write FX;
    property Y: Integer read FY write FY;
    property Width: Integer read FWidth write FWidth;
    property Height: Integer read FHeight write FHeight;
    property Text: string read FText write FText;
    property Enabled: Boolean read FEnabled write FEnabled;
    property Visible: Boolean read FVisible write FVisible;
  end;

  // Mobile UI Manager
  TEkronMobileUI = class
  private
    {$ifdef HAS_RENDERER}
    FRenderer: PSDL_Renderer;
    FFont: PTTF_Font;
    FSmallFont: PTTF_Font;
    {$endif}
    FScreenWidth: Integer;
    FScreenHeight: Integer;
    FGameEngine: TEkronGameEngine;

    // Touch tracking
    FTouchStartX, FTouchStartY: Integer;
    FTouchStartTime: UInt32;
    FIsTouching: Boolean;
    FSelectedCardIndex: Integer;
    FSelectedCardArea: Integer; // 0=none, 1=hand, 2=play area

    // UI Buttons
    FEndTurnButton: TMobileButton;
    FMenuButton: TMobileButton;
    FInfoButton: TMobileButton;

    // UI State
    FShowMenu: Boolean;
    FShowCardInfo: Boolean;
    FInfoCardIndex: Integer;

    {$ifdef HAS_RENDERER}
    procedure RenderHUD;
    procedure RenderMenu;
    procedure RenderCardInfo;
    procedure RenderTouchFeedback;
    {$endif}
    function DetectGesture(AEndX, AEndY: Integer; AEndTime: UInt32): TTouchGesture;
    function GetCardAtPosition(AX, AY: Integer; out CardIndex: Integer; out Area: Integer): Boolean;

  public
    {$ifdef HAS_RENDERER}
    constructor Create(ARenderer: PSDL_Renderer; AScreenWidth, AScreenHeight: Integer; AFontPath: string);
    {$else}
    constructor Create(AScreenWidth, AScreenHeight: Integer);
    {$endif}
    destructor Destroy; override;

    procedure HandleTouchDown(AX, AY: Integer);
    procedure HandleTouchUp(AX, AY: Integer);
    procedure HandleTouchMove(AX, AY: Integer);

    procedure Update(ADeltaTime: Single);
    {$ifdef HAS_RENDERER}
    procedure Render;
    {$endif}

    procedure InitializeGame;

    property GameEngine: TEkronGameEngine read FGameEngine;
    property ScreenWidth: Integer read FScreenWidth;
    property ScreenHeight: Integer read FScreenHeight;
  end;

implementation

const
  CARD_SPACING = 10;
  HAND_Y_OFFSET_PORTRAIT = 80;
  HAND_Y_OFFSET_LANDSCAPE = 60;
  BUTTON_HEIGHT = 60;
  HUD_HEIGHT = 80;
  LONG_PRESS_TIME = 500; // milliseconds
  SWIPE_THRESHOLD = 50; // pixels

{ TMobileButton }

constructor TMobileButton.Create(AX, AY, AWidth, AHeight: Integer; AText: string);
begin
  inherited Create;
  FX := AX;
  FY := AY;
  FWidth := AWidth;
  FHeight := AHeight;
  FText := AText;
  FEnabled := True;
  FVisible := True;
  {$ifdef HAS_RENDERER}
  FTexture := nil;
  {$endif}
end;

destructor TMobileButton.Destroy;
begin
  {$ifdef HAS_RENDERER}
  if FTexture <> nil then
    SDL_DestroyTexture(FTexture);
  {$endif}
  inherited Destroy;
end;

function TMobileButton.ContainsPoint(AX, AY: Integer): Boolean;
begin
  Result := FVisible and FEnabled and
            (AX >= FX) and (AX <= FX + FWidth) and
            (AY >= FY) and (AY <= FY + FHeight);
end;

{$ifdef HAS_RENDERER}
procedure TMobileButton.CreateTexture(ARenderer: PSDL_Renderer; AFont: PTTF_Font);
var
  surface: PSDL_Surface;
  color: TSDL_Color;
begin
  if FTexture <> nil then
  begin
    SDL_DestroyTexture(FTexture);
    FTexture := nil;
  end;

  if AFont = nil then Exit;

  color.r := 255; color.g := 255; color.b := 255; color.a := 255;
  surface := TTF_RenderUTF8_Blended(AFont, PAnsiChar(AnsiString(FText)), color);

  if surface <> nil then
  begin
    FTexture := SDL_CreateTextureFromSurface(ARenderer, surface);
    SDL_FreeSurface(surface);
  end;
end;

procedure TMobileButton.Render(ARenderer: PSDL_Renderer; AFont: PTTF_Font);
var
  rect, textRect: TSDL_Rect;
  tw, th: Integer;
begin
  if not FVisible then Exit;

  // Button background
  if FEnabled then
    SDL_SetRenderDrawColor(ARenderer, 0, 120, 215, 255)
  else
    SDL_SetRenderDrawColor(ARenderer, 128, 128, 128, 255);

  rect.x := FX;
  rect.y := FY;
  rect.w := FWidth;
  rect.h := FHeight;
  SDL_RenderFillRect(ARenderer, @rect);

  // Button border
  SDL_SetRenderDrawColor(ARenderer, 255, 255, 255, 255);
  SDL_RenderDrawRect(ARenderer, @rect);

  // Button text
  if FTexture = nil then
    CreateTexture(ARenderer, AFont);

  if FTexture <> nil then
  begin
    SDL_QueryTexture(FTexture, nil, nil, @tw, @th);
    textRect.x := FX + (FWidth - tw) div 2;
    textRect.y := FY + (FHeight - th) div 2;
    textRect.w := tw;
    textRect.h := th;
    SDL_RenderCopy(ARenderer, FTexture, nil, @textRect);
  end;
end;
{$endif}

{ TEkronMobileUI }

{$ifdef HAS_RENDERER}
constructor TEkronMobileUI.Create(ARenderer: PSDL_Renderer; AScreenWidth, AScreenHeight: Integer; AFontPath: string);
var
  cardWidth, cardHeight: Integer;
begin
  inherited Create;
  FRenderer := ARenderer;
  FScreenWidth := AScreenWidth;
  FScreenHeight := AScreenHeight;

  // Initialize SDL_ttf
  if TTF_Init() < 0 then
    raise Exception.Create('Failed to initialize SDL_ttf');

  // Load fonts
  FFont := TTF_OpenFont(PAnsiChar(AnsiString(AFontPath)), 18);
  FSmallFont := TTF_OpenFont(PAnsiChar(AnsiString(AFontPath)), 14);

  if FFont = nil then
    raise Exception.Create('Failed to load font: ' + AFontPath);

  // Calculate card dimensions based on screen size
  if FScreenHeight > FScreenWidth then
  begin
    // Portrait mode
    cardWidth := (FScreenWidth - 100) div 4;
    cardHeight := Round(cardWidth * 1.4);
  end
  else
  begin
    // Landscape mode
    cardWidth := (FScreenWidth - 150) div 6;
    cardHeight := Round(cardWidth * 1.4);
  end;

  // Initialize game engine
  FGameEngine := TEkronGameEngine.Create(ARenderer, FFont, cardWidth, cardHeight, ptHuman, ptAI, aiMedium);


  // Create buttons
  FEndTurnButton := TMobileButton.Create(
    FScreenWidth - 170, 10, 160, BUTTON_HEIGHT, 'End Turn'
  );

  FMenuButton := TMobileButton.Create(
    10, 10, 120, BUTTON_HEIGHT, 'Menu'
  );

  FInfoButton := TMobileButton.Create(
    140, 10, 120, BUTTON_HEIGHT, 'Info'
  );

  // Initialize state
  FShowMenu := False;
  FShowCardInfo := False;
  FIsTouching := False;
  FSelectedCardIndex := -1;
  FSelectedCardArea := 0;
end;
{$else}
constructor TEkronMobileUI.Create(AScreenWidth, AScreenHeight: Integer);
begin
  inherited Create;
  FScreenWidth := AScreenWidth;
  FScreenHeight := AScreenHeight;

  // Initialize game engine - FIX THIS LINE:
  FGameEngine := TEkronGameEngine.Create(ptHuman, ptAI);

  // Create buttons (without rendering capability)
  FEndTurnButton := TMobileButton.Create(
    FScreenWidth - 170, 10, 160, BUTTON_HEIGHT, 'End Turn'
  );

  FMenuButton := TMobileButton.Create(
    10, 10, 120, BUTTON_HEIGHT, 'Menu'
  );

  FInfoButton := TMobileButton.Create(
    140, 10, 120, BUTTON_HEIGHT, 'Info'
  );

  // Initialize state
  FShowMenu := False;
  FShowCardInfo := False;
  FIsTouching := False;
  FSelectedCardIndex := -1;
  FSelectedCardArea := 0;
end;
{$endif}

destructor TEkronMobileUI.Destroy;
begin
  FEndTurnButton.Free;
  FMenuButton.Free;
  FInfoButton.Free;

  {$ifdef HAS_RENDERER}
  if FFont <> nil then
    TTF_CloseFont(FFont);
  if FSmallFont <> nil then
    TTF_CloseFont(FSmallFont);

  TTF_Quit;
  {$endif}

  FGameEngine.Free;

  inherited Destroy;
end;

procedure TEkronMobileUI.InitializeGame;
var
  card: TEkronCard;
  i, splitAt: Integer;
begin
  // Cards come from the downloaded catalog when available, falling back to
  // its built-in DefaultCardDefs (see CardCatalog.pas) when offline/first run.
  Catalog.StartAsyncRefresh;

  // Split the catalog between the two hands, first half to Player 1, the
  // rest to Player 2 - mirrors the original hardcoded 4/3 split for the
  // default 7-card catalog.
  splitAt := (Catalog.EntryCount + 1) div 2;

  for i := 0 to Catalog.EntryCount - 1 do
  begin
    card := CreateEkronCardFromEntry(Catalog.GetEntry(i));
    if i < splitAt then
      FGameEngine.FPlayer1.Hand.Add(card)
    else
      FGameEngine.FPlayer2.Hand.Add(card);
  end;
end;

function TEkronMobileUI.GetCardAtPosition(AX, AY: Integer; out CardIndex: Integer; out Area: Integer): Boolean;
var
  i: Integer;
  card: TEkronCard;
  cardX, cardY: Integer;
  handY: Integer;
begin
  Result := False;
  CardIndex := -1;
  Area := 0;

  // Determine hand Y position based on orientation
  if FScreenHeight > FScreenWidth then
    handY := FScreenHeight - HAND_Y_OFFSET_PORTRAIT - 100
  else
    handY := FScreenHeight - HAND_Y_OFFSET_LANDSCAPE - 100;

  // Check Player 1's hand (bottom)
  cardX := 50;
  for i := 0 to FGameEngine.FPlayer1.Hand.Count - 1 do
  begin
    card := FGameEngine.FPlayer1.Hand.Cards[i];
    if (AX >= cardX) and (AX <= cardX + card.Width) and
       (AY >= handY) and (AY <= handY + card.Height) then
    begin
      CardIndex := i;
      Area := 1; // Hand
      Result := True;
      Exit;
    end;
    cardX := cardX + card.Width + CARD_SPACING;
  end;

  // Check Player 1's play area
  cardX := 50;
  cardY := handY - 150;
  for i := 0 to FGameEngine.FPlayer1.PlayArea.Count - 1 do
  begin
    card := FGameEngine.FPlayer1.PlayArea[i];
    if (AX >= cardX) and (AX <= cardX + card.Width) and
       (AY >= cardY) and (AY <= cardY + card.Height) then
    begin
      CardIndex := i;
      Area := 2; // Play area
      Result := True;
      Exit;
    end;
    cardX := cardX + card.Width + CARD_SPACING;
  end;
end;

function TEkronMobileUI.DetectGesture(AEndX, AEndY: Integer; AEndTime: UInt32): TTouchGesture;
var
  deltaX, deltaY: Integer;
  deltaTime: UInt32;
  distance: Single;
begin
  Result := tgNone;

  deltaX := AEndX - FTouchStartX;
  deltaY := AEndY - FTouchStartY;
  deltaTime := AEndTime - FTouchStartTime;
  distance := Sqrt(deltaX * deltaX + deltaY * deltaY);

  // Long press
  if (distance < 10) and (deltaTime >= LONG_PRESS_TIME) then
  begin
    Result := tgLongPress;
    Exit;
  end;

  // Tap
  if (distance < 20) and (deltaTime < 300) then
  begin
    Result := tgTap;
    Exit;
  end;

  // Swipe gestures
  if distance >= SWIPE_THRESHOLD then
  begin
    if Abs(deltaX) > Abs(deltaY) then
    begin
      if deltaX > 0 then
        Result := tgSwipeRight
      else
        Result := tgSwipeLeft;
    end
    else
    begin
      if deltaY > 0 then
        Result := tgSwipeDown
      else
        Result := tgSwipeUp;
    end;
  end;
end;

procedure TEkronMobileUI.HandleTouchDown(AX, AY: Integer);
begin
  FIsTouching := True;
  FTouchStartX := AX;
  FTouchStartY := AY;
  {$ifdef HAS_RENDERER}
  FTouchStartTime := SDL_GetTicks();
  {$else}
  FTouchStartTime := 0;
  {$endif}

  // Check if a card was selected
  GetCardAtPosition(AX, AY, FSelectedCardIndex, FSelectedCardArea);
end;

procedure TEkronMobileUI.HandleTouchMove(AX, AY: Integer);
begin
  // Could implement drag preview here
end;

procedure TEkronMobileUI.HandleTouchUp(AX, AY: Integer);
var
  gesture: TTouchGesture;
  endTime: UInt32;
begin
  if not FIsTouching then Exit;

  {$ifdef HAS_RENDERER}
  endTime := SDL_GetTicks();
  {$else}
  endTime := 0;
  {$endif}
  gesture := DetectGesture(AX, AY, endTime);

  // Handle button clicks
  if gesture = tgTap then
  begin
    if FEndTurnButton.ContainsPoint(AX, AY) then
    begin
      // End turn logic
      FShowMenu := False;
    end
    else if FMenuButton.ContainsPoint(AX, AY) then
    begin
      FShowMenu := not FShowMenu;
    end
    else if FInfoButton.ContainsPoint(AX, AY) then
    begin
      FShowCardInfo := not FShowCardInfo;
    end
    else if FSelectedCardIndex >= 0 then
    begin
      // Card was tapped - play it or show info
      if FSelectedCardArea = 1 then // Hand
      begin
        // Move card from hand to play area
        if FSelectedCardIndex < FGameEngine.FPlayer1.Hand.Count then
        begin
          FGameEngine.FPlayer1.PlayArea.Add(
            FGameEngine.FPlayer1.Hand.Cards[FSelectedCardIndex]
          );
          FGameEngine.FPlayer1.Hand.Extract(
            FGameEngine.FPlayer1.Hand.Cards[FSelectedCardIndex]
          );
        end;
      end;
    end;
  end
  else if gesture = tgLongPress then
  begin
    // Show card info on long press
    if FSelectedCardIndex >= 0 then
    begin
      FShowCardInfo := True;
      FInfoCardIndex := FSelectedCardIndex;
    end;
  end
  else if gesture = tgSwipeUp then
  begin
    // Quick play card with swipe up
    if (FSelectedCardIndex >= 0) and (FSelectedCardArea = 1) then
    begin
      if FSelectedCardIndex < FGameEngine.FPlayer1.Hand.Count then
      begin
        FGameEngine.FPlayer1.PlayArea.Add(
          FGameEngine.FPlayer1.Hand.Cards[FSelectedCardIndex]
        );
        FGameEngine.FPlayer1.Hand.Extract(
          FGameEngine.FPlayer1.Hand.Cards[FSelectedCardIndex]
        );
      end;
    end;
  end;

  FIsTouching := False;
  FSelectedCardIndex := -1;
  FSelectedCardArea := 0;
end;

{$ifdef HAS_RENDERER}
procedure TEkronMobileUI.RenderHUD;
begin
  // Render HUD background
  SDL_SetRenderDrawColor(FRenderer, 40, 40, 40, 200);
  SDL_RenderFillRect(FRenderer, nil); // Top bar

  // Render buttons
  FEndTurnButton.Render(FRenderer, FFont);
  FMenuButton.Render(FRenderer, FFont);
  FInfoButton.Render(FRenderer, FFont);
end;

procedure TEkronMobileUI.RenderMenu;
var
  rect: TSDL_Rect;
begin
  if not FShowMenu then Exit;

  // Semi-transparent overlay
  SDL_SetRenderDrawBlendMode(FRenderer, SDL_BLENDMODE_BLEND);
  SDL_SetRenderDrawColor(FRenderer, 0, 0, 0, 180);
  rect.x := 0;
  rect.y := 0;
  rect.w := FScreenWidth;
  rect.h := FScreenHeight;
  SDL_RenderFillRect(FRenderer, @rect);

  // Menu panel
  SDL_SetRenderDrawColor(FRenderer, 60, 60, 60, 255);
  rect.x := FScreenWidth div 4;
  rect.y := FScreenHeight div 4;
  rect.w := FScreenWidth div 2;
  rect.h := FScreenHeight div 2;
  SDL_RenderFillRect(FRenderer, @rect);

  // TODO: Add menu items
end;

procedure TEkronMobileUI.RenderCardInfo;
begin
  if not FShowCardInfo then Exit;

  // TODO: Render detailed card information
end;

procedure TEkronMobileUI.RenderTouchFeedback;
var
  rect: TSDL_Rect;
begin
  if not FIsTouching then Exit;

  // Highlight selected card
  if FSelectedCardIndex >= 0 then
  begin
    SDL_SetRenderDrawBlendMode(FRenderer, SDL_BLENDMODE_BLEND);
    SDL_SetRenderDrawColor(FRenderer, 255, 255, 0, 100);
    // TODO: Calculate and draw highlight rect
  end;
end;

procedure TEkronMobileUI.Render;
begin
  // Clear screen
  SDL_SetRenderDrawColor(FRenderer, 34, 139, 34, 255); // Green background
  SDL_RenderClear(FRenderer);

  // Render game
  FGameEngine.RenderGame;

  // Render HUD
  RenderHUD;

  // Render overlays
  RenderTouchFeedback;
  RenderMenu;
  RenderCardInfo;

  // Present
  SDL_RenderPresent(FRenderer);
end;
{$endif}

procedure TEkronMobileUI.Update(ADeltaTime: Single);
begin
  // Update game logic here
end;

end.
