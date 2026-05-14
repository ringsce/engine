{*******************************************************************************
  Ekron CCG - Main Program Entry Point

  DirectX 10 implementation for Free Pascal
  Optimized for 256MB VRAM systems

  Author: Rings CE Team
  License: GPL-3.0
*******************************************************************************}

program ekronccgdx10;

{$mode objfpc}{$H+}
{$APPTYPE GUI}

uses
  Windows, Messages, SysUtils, CCGGame, DX10Renderer, CCGGame, DX10Renderer;

const
  WINDOW_CLASS_NAME = 'EkronCCGWindow';
  WINDOW_TITLE = 'Ekron CCG - DirectX 10';
  SCREEN_WIDTH = 1280;
  SCREEN_HEIGHT = 720;

var
  Game: TEkronCCGGame = nil;
  WindowHandle: HWND;

{*******************************************************************************
  Window Procedure
*******************************************************************************}
function WindowProc(Wnd: HWND; Msg: UINT; wParam: WPARAM; lParam: LPARAM): LRESULT; stdcall;
begin
  case Msg of
    WM_DESTROY:
      begin
        PostQuitMessage(0);
        Result := 0;
      end;

    WM_CLOSE:
      begin
        if Assigned(Game) then
          Game.Running := False;
        DestroyWindow(Wnd);
        Result := 0;
      end;

    WM_KEYDOWN:
      begin
        // Handle key press
        case wParam of
          VK_ESCAPE:
            begin
              if Assigned(Game) then
                Game.Running := False;
            end;

          VK_F11:
            begin
              // Toggle fullscreen (implementation needed)
            end;
        end;
        Result := 0;
      end;

    WM_LBUTTONDOWN:
      begin
        if Assigned(Game) and Assigned(Game.FGameBoard) then
        begin
          Game.FGameBoard.HandleMouseClick(
            LoWord(lParam),
            HiWord(lParam),
            0 // Left button
          );
        end;
        Result := 0;
      end;

    WM_RBUTTONDOWN:
      begin
        if Assigned(Game) and Assigned(Game.FGameBoard) then
        begin
          Game.FGameBoard.HandleMouseClick(
            LoWord(lParam),
            HiWord(lParam),
            1 // Right button
          );
        end;
        Result := 0;
      end;

    WM_MOUSEMOVE:
      begin
        if Assigned(Game) and Assigned(Game.FGameBoard) then
        begin
          Game.FGameBoard.HandleMouseMove(
            LoWord(lParam),
            HiWord(lParam)
          );
        end;
        Result := 0;
      end;

  else
    Result := DefWindowProc(Wnd, Msg, wParam, lParam);
  end;
end;

{*******************************************************************************
  Create Game Window
*******************************************************************************}
function CreateGameWindow(AWidth, AHeight: Integer; AFullscreen: Boolean): HWND;
var
  WndClass: WNDCLASSEX;
  Style: DWORD;
  ExStyle: DWORD;
  WindowRect: TRect;
  ScreenWidth, ScreenHeight: Integer;
  PosX, PosY: Integer;
begin
  Result := 0;

  // Register window class
  FillChar(WndClass, SizeOf(WndClass), 0);
  WndClass.cbSize := SizeOf(WNDCLASSEX);
  WndClass.style := CS_HREDRAW or CS_VREDRAW or CS_OWNDC;
  WndClass.lpfnWndProc := @WindowProc;
  WndClass.hInstance := HInstance;
  WndClass.hIcon := LoadIcon(0, IDI_APPLICATION);
  WndClass.hCursor := LoadCursor(0, IDC_ARROW);
  WndClass.hbrBackground := GetStockObject(BLACK_BRUSH);
  WndClass.lpszClassName := WINDOW_CLASS_NAME;
  WndClass.hIconSm := LoadIcon(0, IDI_APPLICATION);

  if RegisterClassEx(WndClass) = 0 then
  begin
    MessageBox(0, 'Failed to register window class', 'Error', MB_OK or MB_ICONERROR);
    Exit;
  end;

  // Setup window style
  if AFullscreen then
  begin
    Style := WS_POPUP or WS_VISIBLE;
    ExStyle := WS_EX_APPWINDOW;

    ScreenWidth := GetSystemMetrics(SM_CXSCREEN);
    ScreenHeight := GetSystemMetrics(SM_CYSCREEN);
    PosX := 0;
    PosY := 0;
    AWidth := ScreenWidth;
    AHeight := ScreenHeight;
  end
  else
  begin
    Style := WS_OVERLAPPEDWINDOW or WS_VISIBLE;
    ExStyle := WS_EX_APPWINDOW or WS_EX_WINDOWEDGE;

    ScreenWidth := GetSystemMetrics(SM_CXSCREEN);
    ScreenHeight := GetSystemMetrics(SM_CYSCREEN);
    PosX := (ScreenWidth - AWidth) div 2;
    PosY := (ScreenHeight - AHeight) div 2;
  end;

  // Adjust window rect
  WindowRect.Left := 0;
  WindowRect.Top := 0;
  WindowRect.Right := AWidth;
  WindowRect.Bottom := AHeight;
  AdjustWindowRectEx(WindowRect, Style, False, ExStyle);

  // Create window
  Result := CreateWindowEx(
    ExStyle,
    WINDOW_CLASS_NAME,
    WINDOW_TITLE,
    Style,
    PosX, PosY,
    WindowRect.Right - WindowRect.Left,
    WindowRect.Bottom - WindowRect.Top,
    0, 0, HInstance, nil
  );

  if Result = 0 then
  begin
    MessageBox(0, 'Failed to create window', 'Error', MB_OK or MB_ICONERROR);
    Exit;
  end;

  ShowWindow(Result, SW_SHOW);
  SetForegroundWindow(Result);
  SetFocus(Result);
  UpdateWindow(Result);
end;

{*******************************************************************************
  Initialize Application
*******************************************************************************}
function InitializeApplication: Boolean;
begin
  Result := False;

  WriteLn('===========================================');
  WriteLn('Ekron CCG - DirectX 10 Edition');
  WriteLn('Optimized for 256MB VRAM');
  WriteLn('===========================================');
  WriteLn('');

  // Create window
  WriteLn('Creating game window...');
  WindowHandle := CreateGameWindow(SCREEN_WIDTH, SCREEN_HEIGHT, False);
  if WindowHandle = 0 then
  begin
    WriteLn('Failed to create window');
    Exit;
  end;
  WriteLn('Window created successfully');

  // Create game instance
  WriteLn('');
  WriteLn('Initializing game...');
  Game := TEkronCCGGame.Create;
  if not Game.Initialize(WindowHandle, SCREEN_WIDTH, SCREEN_HEIGHT) then
  begin
    WriteLn('Failed to initialize game');
    FreeAndNil(Game);
    DestroyWindow(WindowHandle);
    Exit;
  end;

  WriteLn('Game initialized successfully');
  WriteLn('');
  WriteLn('Memory optimization: Active');
  WriteLn('Texture compression: BC1/DXT1');
  WriteLn('Max texture size: 512x512');
  WriteLn('');
  WriteLn('Controls:');
  WriteLn('  ESC       - Quit');
  WriteLn('  F11       - Toggle fullscreen');
  WriteLn('  Mouse     - Select and play cards');
  WriteLn('');
  WriteLn('Starting game loop...');
  WriteLn('===========================================');

  Result := True;
end;

{*******************************************************************************
  Cleanup Application
*******************************************************************************}
procedure CleanupApplication;
begin
  WriteLn('');
  WriteLn('Shutting down...');

  if Assigned(Game) then
  begin
    WriteLn('Releasing game resources...');
    FreeAndNil(Game);
  end;

  if WindowHandle <> 0 then
  begin
    WriteLn('Destroying window...');
    DestroyWindow(WindowHandle);
    WindowHandle := 0;
  end;

  UnregisterClass(WINDOW_CLASS_NAME, HInstance);

  WriteLn('Cleanup complete');
  WriteLn('===========================================');
end;

{*******************************************************************************
  Load Sample Cards (for testing)
*******************************************************************************}
procedure LoadSampleCards;
var
  CardData: TCardData;
begin
  if not Assigned(Game) or not Assigned(Game.FGameBoard) then Exit;

  WriteLn('Loading sample cards...');

  // Sample Creature Card 1
  CardData.ID := 1;
  CardData.Name := 'Fire Dragon';
  CardData.CardType := ctCreature;
  CardData.Rarity := crRare;
  CardData.Cost := 5;
  CardData.Attack := 7;
  CardData.Defense := 6;
  CardData.Description := 'Flying. When Fire Dragon enters the battlefield, deal 3 damage to target creature or player.';
  CardData.TexturePath := 'assets\cards\dragon_fire.png';
  CardData.IsPlayable := True;
  CardData.IsSelected := False;

  // Add card to player 1's deck
  SetLength(Game.FGameBoard.Player1.FDeck, Length(Game.FGameBoard.Player1.FDeck) + 1);
  Game.FGameBoard.Player1.FDeck[High(Game.FGameBoard.Player1.FDeck)] :=
    TCard.Create(Game.FRenderer, CardData);

  // Sample Creature Card 2
  CardData.ID := 2;
  CardData.Name := 'Forest Guardian';
  CardData.CardType := ctCreature;
  CardData.Rarity := crCommon;
  CardData.Cost := 3;
  CardData.Attack := 4;
  CardData.Defense := 4;
  CardData.Description := 'Defender. Forest Guardian can block an additional creature.';
  CardData.TexturePath := 'assets\cards\guardian_forest.png';

  SetLength(Game.FGameBoard.Player1.FDeck, Length(Game.FGameBoard.Player1.FDeck) + 1);
  Game.FGameBoard.Player1.FDeck[High(Game.FGameBoard.Player1.FDeck)] :=
    TCard.Create(Game.FRenderer, CardData);

  // Sample Spell Card
  CardData.ID := 3;
  CardData.Name := 'Lightning Bolt';
  CardData.CardType := ctSpell;
  CardData.Rarity := crUncommon;
  CardData.Cost := 1;
  CardData.Attack := 0;
  CardData.Defense := 0;
  CardData.Description := 'Lightning Bolt deals 3 damage to any target.';
  CardData.TexturePath := 'assets\cards\spell_lightning.png';

  SetLength(Game.FGameBoard.Player1.FDeck, Length(Game.FGameBoard.Player1.FDeck) + 1);
  Game.FGameBoard.Player1.FDeck[High(Game.FGameBoard.Player1.FDeck)] :=
    TCard.Create(Game.FRenderer, CardData);

  // Start the game
  Game.FGameBoard.StartGame;

  WriteLn('Sample cards loaded: ', Length(Game.FGameBoard.Player1.FDeck), ' cards in deck');
end;

{*******************************************************************************
  Main Program
*******************************************************************************}
begin
  try
    if not InitializeApplication then
    begin
      WriteLn('Application initialization failed');
      Halt(1);
    end;

    // Load sample cards for testing
    LoadSampleCards;

    // Run game loop
    Game.Run;

  except
    on E: Exception do
    begin
      WriteLn('Fatal error: ', E.Message);
      MessageBox(0, PChar('Fatal error: ' + E.Message), 'Error',
        MB_OK or MB_ICONERROR);
    end;
  end;

  CleanupApplication;
end.
