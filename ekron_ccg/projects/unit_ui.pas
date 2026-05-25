unit unit_ui;
{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, SDL2, SDL2_ttf;

type
  TUIColor = record r, g, b, a: Byte; end;

  TButton = record
    Rect:     TSDL_Rect;
    Caption:  string;
    Hovered:  Boolean;
    Pressed:  Boolean;
    Enabled:  Boolean;
  end;

  TTextBox = record
    Rect:        TSDL_Rect;
    Label_:      string;       // label rendered above
    Text:        string;       // current input
    Placeholder: string;
    Focused:     Boolean;
    Masked:      Boolean;      // true => render as '*'
    MaxLength:   Integer;
  end;

  PButton  = ^TButton;
  PTextBox = ^TTextBox;

{ Constructors / helpers }
function MakeColor(r, g, b: Byte; a: Byte = 255): TUIColor;
function MakeRect(x, y, w, h: Integer): TSDL_Rect;
function MakeButton(x, y, w, h: Integer; const Caption: string): TButton;
function MakeTextBox(x, y, w, h: Integer; const Lbl, Placeholder: string;
                    Masked: Boolean = False; MaxLen: Integer = 64): TTextBox;

function PointInRect(x, y: Integer; const R: TSDL_Rect): Boolean;

{ Drawing }
procedure FillRect(Ren: PSDL_Renderer; const R: TSDL_Rect; c: TUIColor);
procedure StrokeRect(Ren: PSDL_Renderer; const R: TSDL_Rect; c: TUIColor);
procedure DrawText(Ren: PSDL_Renderer; Font: PTTF_Font;
                   const S: string; x, y: Integer; c: TUIColor);
procedure DrawTextCentered(Ren: PSDL_Renderer; Font: PTTF_Font;
                   const S: string; const R: TSDL_Rect; c: TUIColor);

procedure DrawButton(Ren: PSDL_Renderer; Font: PTTF_Font; const B: TButton);
procedure DrawTextBox(Ren: PSDL_Renderer; Font, SmallFont: PTTF_Font;
                      const T: TTextBox);

{ Input helpers for the focused text box }
procedure TextBoxAppend(var T: TTextBox; const s: string);
procedure TextBoxBackspace(var T: TTextBox);

implementation

function MakeColor(r, g, b: Byte; a: Byte): TUIColor;
begin
  Result.r := r; Result.g := g; Result.b := b; Result.a := a;
end;

function MakeRect(x, y, w, h: Integer): TSDL_Rect;
begin
  Result.x := x; Result.y := y; Result.w := w; Result.h := h;
end;

function MakeButton(x, y, w, h: Integer; const Caption: string): TButton;
begin
  Result.Rect    := MakeRect(x, y, w, h);
  Result.Caption := Caption;
  Result.Hovered := False;
  Result.Pressed := False;
  Result.Enabled := True;
end;

function MakeTextBox(x, y, w, h: Integer; const Lbl, Placeholder: string;
                    Masked: Boolean; MaxLen: Integer): TTextBox;
begin
  Result.Rect        := MakeRect(x, y, w, h);
  Result.Label_      := Lbl;
  Result.Text        := '';
  Result.Placeholder := Placeholder;
  Result.Focused     := False;
  Result.Masked      := Masked;
  Result.MaxLength   := MaxLen;
end;

function PointInRect(x, y: Integer; const R: TSDL_Rect): Boolean;
begin
  Result := (x >= R.x) and (x < R.x + R.w) and
            (y >= R.y) and (y < R.y + R.h);
end;

procedure FillRect(Ren: PSDL_Renderer; const R: TSDL_Rect; c: TUIColor);
begin
  SDL_SetRenderDrawColor(Ren, c.r, c.g, c.b, c.a);
  SDL_RenderFillRect(Ren, @R);
end;

procedure StrokeRect(Ren: PSDL_Renderer; const R: TSDL_Rect; c: TUIColor);
begin
  SDL_SetRenderDrawColor(Ren, c.r, c.g, c.b, c.a);
  SDL_RenderDrawRect(Ren, @R);
end;

procedure DrawText(Ren: PSDL_Renderer; Font: PTTF_Font;
                   const S: string; x, y: Integer; c: TUIColor);
var
  Surf: PSDL_Surface;
  Tex:  PSDL_Texture;
  Dst:  TSDL_Rect;
  Col:  TSDL_Color;
begin
  if S = '' then Exit;
  Col.r := c.r; Col.g := c.g; Col.b := c.b; Col.a := c.a;
  Surf := TTF_RenderUTF8_Blended(Font, PChar(S), Col);
  if Surf = nil then Exit;
  Tex := SDL_CreateTextureFromSurface(Ren, Surf);
  Dst.x := x;  Dst.y := y;
  Dst.w := Surf^.w;
  Dst.h := Surf^.h;
  SDL_RenderCopy(Ren, Tex, nil, @Dst);
  SDL_DestroyTexture(Tex);
  SDL_FreeSurface(Surf);
end;

procedure DrawTextCentered(Ren: PSDL_Renderer; Font: PTTF_Font;
                   const S: string; const R: TSDL_Rect; c: TUIColor);
var
  w, h: Integer;
begin
  if S = '' then Exit;
  TTF_SizeUTF8(Font, PChar(S), @w, @h);
  DrawText(Ren, Font, S,
           R.x + (R.w - w) div 2,
           R.y + (R.h - h) div 2, c);
end;

procedure DrawButton(Ren: PSDL_Renderer; Font: PTTF_Font; const B: TButton);
var
  bg, border, fg: TUIColor;
begin
  if not B.Enabled then
  begin
    bg     := MakeColor( 70, 70, 80);
    border := MakeColor(100,100,110);
    fg     := MakeColor(160,160,170);
  end
  else if B.Pressed then
  begin
    bg     := MakeColor( 50,110,180);
    border := MakeColor( 90,160,230);
    fg     := MakeColor(255,255,255);
  end
  else if B.Hovered then
  begin
    bg     := MakeColor( 75,140,210);
    border := MakeColor(120,180,240);
    fg     := MakeColor(255,255,255);
  end
  else
  begin
    bg     := MakeColor( 60,120,190);
    border := MakeColor( 90,160,220);
    fg     := MakeColor(245,245,250);
  end;

  FillRect(Ren, B.Rect, bg);
  StrokeRect(Ren, B.Rect, border);
  DrawTextCentered(Ren, Font, B.Caption, B.Rect, fg);
end;

procedure DrawTextBox(Ren: PSDL_Renderer; Font, SmallFont: PTTF_Font;
                      const T: TTextBox);
var
  bg, border, fg, ph: TUIColor;
  Display: string;
  Cursor:  TSDL_Rect;
  TextW, TextH: Integer;
  i: Integer;
begin
  bg     := MakeColor(28, 30, 36);
  if T.Focused then
    border := MakeColor(110,170,240)
  else
    border := MakeColor( 70, 75, 85);
  fg := MakeColor(235,235,240);
  ph := MakeColor(120,125,135);

  // label above the box
  if T.Label_ <> '' then
    DrawText(Ren, SmallFont, T.Label_, T.Rect.x, T.Rect.y - 22,
             MakeColor(200,205,215));

  FillRect(Ren, T.Rect, bg);
  StrokeRect(Ren, T.Rect, border);

  if T.Text = '' then
  begin
    if T.Placeholder <> '' then
      DrawText(Ren, Font, T.Placeholder,
               T.Rect.x + 10,
               T.Rect.y + (T.Rect.h - 20) div 2, ph);
  end
  else
  begin
    if T.Masked then
    begin
      Display := '';
      for i := 1 to Length(T.Text) do Display := Display + '*';
    end
    else
      Display := T.Text;

    DrawText(Ren, Font, Display,
             T.Rect.x + 10,
             T.Rect.y + (T.Rect.h - 20) div 2, fg);
  end;

  // blinking cursor (simple: based on SDL_GetTicks)
  if T.Focused and ((SDL_GetTicks div 500) mod 2 = 0) then
  begin
    if T.Text = '' then
    begin
      TextW := 0;
      TextH := 20;
    end
    else
    begin
      if T.Masked then
        Display := StringOfChar('*', Length(T.Text))
      else
        Display := T.Text;
      TTF_SizeUTF8(Font, PChar(Display), @TextW, @TextH);
    end;
    Cursor.x := T.Rect.x + 10 + TextW + 1;
    Cursor.y := T.Rect.y + (T.Rect.h - TextH) div 2;
    Cursor.w := 2;
    Cursor.h := TextH;
    FillRect(Ren, Cursor, fg);
  end;
end;

procedure TextBoxAppend(var T: TTextBox; const s: string);
begin
  if Length(T.Text) + Length(s) <= T.MaxLength then
    T.Text := T.Text + s;
end;

procedure TextBoxBackspace(var T: TTextBox);
var
  L: Integer;
begin
  L := Length(T.Text);
  if L = 0 then Exit;
  // remove one UTF-8 codepoint
  while (L > 1) and ((Byte(T.Text[L]) and $C0) = $80) do Dec(L);
  SetLength(T.Text, L - 1);
end;

end.
