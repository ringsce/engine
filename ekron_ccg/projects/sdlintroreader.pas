unit SDLIntroReader;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, SDL2, SDL2_ttf, unit_ui;

type
  TIntroFinishedEvent = procedure of object;

  TIntroLine = record
    Text: string;
    Y: Integer;         // top of this line, in full-content coordinates
    GapBefore: Boolean;  // extra paragraph gap was applied above this line
  end;

  { Renders the King Ekron backstory as one continuous, drag-to-scroll
    passage (touch-drag on mobile, mouse-drag on desktop) with a fixed
    Continue button - the SDL-rendered equivalent of the desktop LCL app's
    TfrmIntroReader, sharing the same source text (kingekronintro.inc). }
  TIntroReader = class
  private
    FRen:      PSDL_Renderer;
    FFont:     PTTF_Font;
    FBigFont:  PTTF_Font;
    FWinW, FWinH: Integer;

    FLines: array of TIntroLine;
    FContentHeight: Integer;
    FScrollY: Integer;
    FMaxScroll: Integer;

    FDragging:      Boolean;
    FDragStartY:    Integer;
    FDragStartScroll: Integer;

    FBtnContinue: TButton;
    FOnFinished: TIntroFinishedEvent;
    FDebugInfo: string; // TEMP: shows last received event for on-device diagnosis

    procedure BuildLines;
    procedure ClampScroll;
  public
    constructor Create(ARenderer: PSDL_Renderer; AFont, ABigFont: PTTF_Font;
      AWinW, AWinH: Integer);

    procedure HandleMouseMotion(mx, my: Integer);
    procedure HandleMouseDown(mx, my: Integer);
    procedure HandleMouseUp(mx, my: Integer);
    procedure Render;

    property OnFinished: TIntroFinishedEvent read FOnFinished write FOnFinished;
  end;

implementation

{$I kingekronintro.inc}

const
  MARGIN       = 40;
  LINE_HEIGHT  = 24;
  PARA_GAP     = 10;
  TEXT_TOP     = 80;
  DRAG_THRESHOLD = 6; // pixels of movement before a press counts as a drag, not a tap

// Splits a page's text (paragraphs joined by a blank line, i.e. #10#10)
// back into individual paragraphs. Plain char-scanning rather than
// TStringList.Text/LineBreak handling, since the latter can normalize or
// collapse blank lines in ways we don't want here.
procedure SplitParagraphs(const PageText: string; List: TStrings);
var
  i, start: Integer;
begin
  start := 1;
  i := 1;
  while i <= Length(PageText) do
  begin
    if (PageText[i] = #10) and (i < Length(PageText)) and (PageText[i + 1] = #10) then
    begin
      List.Add(Copy(PageText, start, i - start));
      i := i + 2;
      start := i;
    end
    else
      Inc(i);
  end;
  List.Add(Copy(PageText, start, Length(PageText) - start + 1));
end;

constructor TIntroReader.Create(ARenderer: PSDL_Renderer; AFont, ABigFont: PTTF_Font;
  AWinW, AWinH: Integer);
begin
  inherited Create;
  FRen     := ARenderer;
  FFont    := AFont;
  FBigFont := ABigFont;
  FWinW    := AWinW;
  FWinH    := AWinH;
  FScrollY := 0;
  FBtnContinue := MakeButton(AWinW - 150, AWinH - 60, 120, 40, 'Continue');
  FDebugInfo := Format('no events yet, win=%dx%d', [AWinW, AWinH]);
  BuildLines;
end;

procedure TIntroReader.BuildLines;
var
  Paragraphs: TStringList;
  p, i, y, count, cap: Integer;
  IsFirstParagraphOverall: Boolean;

  procedure AppendLine(const AText: string; AGapBefore: Boolean);
  begin
    if count >= cap then
    begin
      cap := cap * 2;
      SetLength(FLines, cap);
    end;
    FLines[count].Text := AText;
    FLines[count].Y := y;
    FLines[count].GapBefore := AGapBefore;
    if AGapBefore then Inc(y, PARA_GAP);
    Inc(y, LINE_HEIGHT);
    Inc(count);
  end;

  procedure WrapParagraph(const Text: string; GapBeforeFirstLine: Boolean);
  var
    Pos, StartPos: Integer;
    CurWord, CurLine, TestLine: string;
    TW, TH: Integer;
    FirstLine: Boolean;
  begin
    Pos := 1;
    CurLine := '';
    FirstLine := True;
    while Pos <= Length(Text) do
    begin
      while (Pos <= Length(Text)) and (Text[Pos] = ' ') do Inc(Pos);
      StartPos := Pos;
      while (Pos <= Length(Text)) and (Text[Pos] <> ' ') do Inc(Pos);
      CurWord := Copy(Text, StartPos, Pos - StartPos);
      if CurWord = '' then Continue;

      if CurLine = '' then
        TestLine := CurWord
      else
        TestLine := CurLine + ' ' + CurWord;

      TTF_SizeUTF8(FFont, PChar(TestLine), @TW, @TH);
      if (TW > FWinW - MARGIN * 2) and (CurLine <> '') then
      begin
        AppendLine(CurLine, FirstLine and GapBeforeFirstLine);
        FirstLine := False;
        CurLine := CurWord;
      end
      else
        CurLine := TestLine;
    end;
    if CurLine <> '' then
      AppendLine(CurLine, FirstLine and GapBeforeFirstLine);
  end;

begin
  cap := 64;
  count := 0;
  y := TEXT_TOP;
  SetLength(FLines, cap);

  IsFirstParagraphOverall := True;
  for p := 0 to IntroPageCount - 1 do
  begin
    Paragraphs := TStringList.Create;
    try
      SplitParagraphs(IntroPages[p], Paragraphs);
      for i := 0 to Paragraphs.Count - 1 do
      begin
        WrapParagraph(Paragraphs[i], not IsFirstParagraphOverall);
        IsFirstParagraphOverall := False;
      end;
    finally
      Paragraphs.Free;
    end;
  end;

  SetLength(FLines, count);
  FContentHeight := y;
  ClampScroll;
end;

procedure TIntroReader.ClampScroll;
begin
  FMaxScroll := FContentHeight + 70 - FWinH; // +70: bottom breathing room
  if FMaxScroll < 0 then FMaxScroll := 0;
  if FScrollY < 0 then FScrollY := 0;
  if FScrollY > FMaxScroll then FScrollY := FMaxScroll;
end;

procedure TIntroReader.Render;
var
  TitleRect: TSDL_Rect;
  i, screenY: Integer;
begin
  SDL_SetRenderDrawColor(FRen, 10, 10, 14, 255);
  SDL_RenderClear(FRen);

  for i := 0 to High(FLines) do
  begin
    screenY := FLines[i].Y - FScrollY;
    if FLines[i].GapBefore then Inc(screenY, PARA_GAP);
    if screenY < TEXT_TOP - LINE_HEIGHT then Continue;
    if screenY > FWinH then Break;
    DrawText(FRen, FFont, FLines[i].Text, MARGIN, screenY,
      MakeColor(225, 225, 230));
  end;

  // Fixed title bar and Continue button, drawn last so they stay on top
  // of the scrolling text (and don't scroll themselves).
  FillRect(FRen, MakeRect(0, 0, FWinW, TEXT_TOP - 20), MakeColor(10, 10, 14));
  TitleRect := MakeRect(0, 16, FWinW, 40);
  DrawTextCentered(FRen, FBigFont, 'Ekron Old Lands - ' + IntroTitle, TitleRect,
    MakeColor(235, 235, 245));

  // Simple scroll position indicator on the right edge.
  if FMaxScroll > 0 then
  begin
    FillRect(FRen, MakeRect(FWinW - 6, TEXT_TOP,
      4, FWinH - TEXT_TOP), MakeColor(40, 40, 48));
    FillRect(FRen, MakeRect(FWinW - 6,
      TEXT_TOP + Round((FWinH - TEXT_TOP - 40) * (FScrollY / FMaxScroll)),
      4, 40), MakeColor(90, 140, 210));
  end;

  DrawButton(FRen, FFont, FBtnContinue);

  // TEMP diagnostic: shows the last event this instance actually received.
  FillRect(FRen, MakeRect(0, FWinH - 26, FWinW, 26), MakeColor(200, 30, 30));
  DrawText(FRen, FFont, FDebugInfo, 10, FWinH - 24, MakeColor(255, 255, 255));

  SDL_RenderPresent(FRen);
end;

procedure TIntroReader.HandleMouseMotion(mx, my: Integer);
begin
  FDebugInfo := Format('MOVE %d,%d drag=%s', [mx, my, BoolToStr(FDragging, True)]);
  FBtnContinue.Hovered := PointInRect(mx, my, FBtnContinue.Rect);
  if FDragging then
  begin
    FScrollY := FDragStartScroll - (my - FDragStartY);
    ClampScroll;
  end;
end;

procedure TIntroReader.HandleMouseDown(mx, my: Integer);
begin
  FDebugInfo := Format('DOWN %d,%d btnRect=%d,%d,%d,%d', [mx, my,
    FBtnContinue.Rect.x, FBtnContinue.Rect.y, FBtnContinue.Rect.w, FBtnContinue.Rect.h]);
  if PointInRect(mx, my, FBtnContinue.Rect) then
    FBtnContinue.Pressed := True
  else
  begin
    FDragging := True;
    FDragStartY := my;
    FDragStartScroll := FScrollY;
  end;
end;

procedure TIntroReader.HandleMouseUp(mx, my: Integer);
var
  WasDrag: Boolean;
begin
  WasDrag := FDragging and (Abs(my - FDragStartY) > DRAG_THRESHOLD);
  FDebugInfo := Format('UP %d,%d pressed=%s wasDrag=%s', [mx, my,
    BoolToStr(FBtnContinue.Pressed, True), BoolToStr(WasDrag, True)]);
  FDragging := False;

  if FBtnContinue.Pressed then
  begin
    FBtnContinue.Pressed := False;
    if (not WasDrag) and PointInRect(mx, my, FBtnContinue.Rect) then
      if Assigned(FOnFinished) then FOnFinished();
  end;
end;

end.
