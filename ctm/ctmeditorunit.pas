unit CTMEditorUnit;

{ ============================================================
  CTMEditorUnit — embeddable CLI editor for CTM Interpreter
  ------------------------------------------------------------
  Exposes a single public procedure:

    OpenCTMEditor(FileName: string)

  Called by ctminterpreter.lpr when the user passes :edit:

    ctminterpreter :edit              -- new empty buffer
    ctminterpreter :edit myfile.ctm   -- open existing file
    ctminterpreter :edit myfile.scm   -- Scheme highlighting
    ctminterpreter :edit myfile.kayte -- Kayte highlighting

  All editor state, rendering, and key handling lives inside
  this unit's implementation section.  TermUtils and EditorHL
  are the only non-standard dependencies.
  ============================================================ }

{$mode objfpc}{$H+}

interface

{ Open the CTM CLI editor.  Pass an empty string for a new buffer. }
procedure OpenCTMEditor(const FileName: string = '');

implementation

uses
  SysUtils, StrUtils, Classes, Process,
  TermUtils, EditorHL, GitClientUnit;

{ ============================================================
  Constants
  ============================================================ }
const
  GUTTER_W  = 6;    { "  999 │ " }
  TAB_SIZE  = 2;
  MAX_UNDO  = 200;

  { UI palette }
  BG_BAR    = '#272822';
  FG_BAR    = '#f8f8f2';
  FG_LNUM   = '#75715e';
  FG_CURLN  = '#a6e22e';
  BG_STATUS = '#49483e';
  FG_STATUS = '#f8f8f2';
  FG_HINT   = '#66d9ef';
  FG_WARN   = '#f92672';
  FG_MSG    = '#a6e22e';
  FG_GIT    = '#a6e22e';   { git branch label — green }

{ ============================================================
  Types
  ============================================================ }
type
  TUndoKind = (ukLine, ukInsertLine, ukDeleteLine);

  TUndoItem = record
    Kind    : TUndoKind;
    LineNum : Integer;
    OldText : string;
    CurRow  : Integer;
    CurCol  : Integer;
  end;

  TEditor = record
    Lines    : TStringList;
    FileName : string;
    FileType : string;
    Modified : Boolean;

    Row, Col          : Integer;   { cursor — 1-based document coords }
    TopLine, LeftCol  : Integer;   { viewport — 1-based }
    TW, TH            : Integer;   { terminal size }

    Undo    : array[0..MAX_UNDO - 1] of TUndoItem;
    UndoTop : Integer;

    StatusMsg  : string;
    StatusIsErr: Boolean;
    LastSearch : string;

    { Git integration }
    GitBranch  : string;   { current branch, '' if not a repo }
    GitClient  : TGitClient;
  end;

{ ============================================================
  Small helpers
  ============================================================ }

function Max(A, B: Integer): Integer; inline;
begin if A > B then Result := A else Result := B; end;

function Min(A, B: Integer): Integer; inline;
begin if A < B then Result := A else Result := B; end;

function Clamp(V, Lo, Hi: Integer): Integer; inline;
begin
  if V < Lo then Result := Lo
  else if V > Hi then Result := Hi
  else Result := V;
end;

function DocLen(var E: TEditor): Integer; inline;
begin Result := E.Lines.Count; end;

function EditH(var E: TEditor): Integer; inline;
begin Result := E.TH - 3; end;    { title + status + hints }

procedure SetStatus(var E: TEditor; const Msg: string;
                    IsErr: Boolean = False);
begin
  E.StatusMsg    := Msg;
  E.StatusIsErr  := IsErr;
end;

{ ============================================================
  Undo
  ============================================================ }

procedure PushUndo(var E: TEditor; Kind: TUndoKind;
                   LineNum: Integer; const OldText: string);
var Slot: Integer;
begin
  Slot := E.UndoTop mod MAX_UNDO;
  E.Undo[Slot].Kind    := Kind;
  E.Undo[Slot].LineNum := LineNum;
  E.Undo[Slot].OldText := OldText;
  E.Undo[Slot].CurRow  := E.Row;
  E.Undo[Slot].CurCol  := E.Col;
  Inc(E.UndoTop);
end;

procedure DoUndo(var E: TEditor);
var U: TUndoItem;
begin
  if E.UndoTop = 0 then
  begin
    SetStatus(E, 'Nothing to undo.', True);
    Exit;
  end;
  Dec(E.UndoTop);
  U := E.Undo[E.UndoTop mod MAX_UNDO];

  case U.Kind of
    ukLine:
      if (U.LineNum >= 1) and (U.LineNum <= E.Lines.Count) then
        E.Lines[U.LineNum - 1] := U.OldText;
    ukInsertLine:
      if (U.LineNum >= 1) and (U.LineNum <= E.Lines.Count) then
        E.Lines.Delete(U.LineNum - 1);
    ukDeleteLine:
      if U.LineNum <= E.Lines.Count then
        E.Lines.Insert(U.LineNum - 1, U.OldText)
      else
        E.Lines.Add(U.OldText);
  end;

  E.Row := U.CurRow;
  E.Col := U.CurCol;
  E.Modified := True;
  SetStatus(E, 'Undo.');
end;

{ ============================================================
  Viewport / cursor clamping
  ============================================================ }

procedure AdjustViewport(var E: TEditor);
begin
  if E.Row < E.TopLine then E.TopLine := E.Row;
  if E.Row >= E.TopLine + EditH(E) then
    E.TopLine := E.Row - EditH(E) + 1;
  if E.Col < E.LeftCol then E.LeftCol := E.Col;
  if E.Col >= E.LeftCol + (E.TW - GUTTER_W) then
    E.LeftCol := E.Col - (E.TW - GUTTER_W) + 1;
end;

procedure ClampCursor(var E: TEditor);
var LineLen: Integer;
begin
  E.Row := Clamp(E.Row, 1, Max(1, DocLen(E)));
  if E.Row <= DocLen(E) then
    LineLen := Length(E.Lines[E.Row - 1])
  else
    LineLen := 0;
  E.Col := Clamp(E.Col, 1, LineLen + 1);
  AdjustViewport(E);
end;

{ ============================================================
  Rendering
  ============================================================ }

procedure DrawTitleBar(var E: TEditor);
var Title, Info, Branch: string; Pad: Integer;
begin
  GotoXY(1, 1);
  Write(BgHex(BG_BAR) + FgHex(FG_BAR) + Bold);

  Title := ' CTM Editor';
  if E.FileName <> '' then
    Title := Title + '  │  ' + ExtractFileName(E.FileName)
  else
    Title := Title + '  │  [new]';
  if E.Modified then Title := Title + ' *';

  { Git branch badge }
  Branch := '';
  if E.GitBranch <> '' then
    Branch := '  ⎇ ' + E.GitBranch;

  if E.FileType <> '' then
    Info := Branch + Format('  Ln %d  Col %d  [%s] ',
              [E.Row, E.Col, UpperCase(E.FileType)])
  else
    Info := Branch + Format('  Ln %d  Col %d ', [E.Row, E.Col]);

  Pad := E.TW - Length(Title) - Length(Info);
  if Pad < 0 then Pad := 0;
  Write(Title, StringOfChar(' ', Pad));
  if E.GitBranch <> '' then
  begin
    Write(ResetAttr + BgHex(BG_BAR) + FgHex(FG_GIT) + Bold);
    Write('  ⎇ ', E.GitBranch);
    Write(ResetAttr + BgHex(BG_BAR) + FgHex(FG_BAR));
    { remaining info without branch }
    if E.FileType <> '' then
      Write(Format('  Ln %d  Col %d  [%s] ', [E.Row, E.Col, UpperCase(E.FileType)]))
    else
      Write(Format('  Ln %d  Col %d ', [E.Row, E.Col]));
  end
  else
    Write(Info);
  Write(ResetAttr);
end;

procedure DrawLine(var E: TEditor; ScreenRow, DocRow: Integer);
var
  LineText, Visible, Hilited: string;
  GutStr: string;
  AvailW: Integer;
begin
  GotoXY(1, ScreenRow + 1);   { +1: row 1 is title bar }
  ClearToEOL;

  if DocRow <= DocLen(E) then
  begin
    if DocRow = E.Row then
      GutStr := FgHex(FG_CURLN) + Bold
    else
      GutStr := FgHex(FG_LNUM);
    GutStr := GutStr + Format('%5d', [DocRow]) + '│' + ResetAttr + ' ';
  end
  else
    GutStr := FgHex(FG_LNUM) + '     │ ' + ResetAttr;

  Write(GutStr);
  if DocRow > DocLen(E) then Exit;

  AvailW   := E.TW - GUTTER_W - 1;
  LineText := E.Lines[DocRow - 1];

  if E.LeftCol > 1 then
  begin
    if E.LeftCol > Length(LineText) + 1 then LineText := ''
    else LineText := Copy(LineText, E.LeftCol, MaxInt);
  end;

  if Length(LineText) > AvailW then
    Visible := Copy(LineText, 1, AvailW)
  else
    Visible := LineText;

  Hilited := HighlightLine(Visible, E.FileType);
  Write(Hilited);
end;

procedure DrawEditArea(var E: TEditor);
var SR, DR: Integer;
begin
  for SR := 1 to EditH(E) do
  begin
    DR := E.TopLine + SR - 1;
    DrawLine(E, SR, DR);
  end;
end;

procedure DrawStatusBar(var E: TEditor);
begin
  GotoXY(1, E.TH - 1);
  Write(BgHex(BG_STATUS));
  ClearToEOL;
  if E.StatusMsg <> '' then
  begin
    if E.StatusIsErr then Write(FgHex(FG_WARN) + Bold)
    else Write(FgHex(FG_MSG) + Bold);
    Write(' ', Copy(E.StatusMsg, 1, E.TW - 2));
  end;
  Write(ResetAttr);
end;

procedure DrawHintBar(var E: TEditor);
const
  Hints = ' ^S Save  ^Q Quit  ^Z Undo  ^F Find  F2 Status  F3 Diff  F4 Log  F5 Commit  F10 Push  F12 Branch';
begin
  GotoXY(1, E.TH);
  Write(BgHex(BG_BAR) + FgHex(FG_HINT));
  ClearToEOL;
  Write(Copy(Hints, 1, E.TW));
  Write(ResetAttr);
end;

procedure PlaceCursor(var E: TEditor);
begin
  GotoXY(E.Col - E.LeftCol + GUTTER_W + 2, E.Row - E.TopLine + 2);
end;

procedure Redraw(var E: TEditor);
begin
  GetTermSize(E.TW, E.TH);
  HideCursor;
  DrawTitleBar(E);
  DrawEditArea(E);
  DrawStatusBar(E);
  DrawHintBar(E);
  PlaceCursor(E);
  ShowCursor;
end;

{ ============================================================
  File I/O
  ============================================================ }

procedure LoadFile(var E: TEditor; const FN: string);
begin
  E.Lines.Clear;
  if (FN <> '') and FileExists(FN) then
  begin
    E.Lines.LoadFromFile(FN);
    SetStatus(E, 'Loaded: ' + FN);
  end
  else
  begin
    E.Lines.Add('');
    if FN <> '' then
      SetStatus(E, 'New file: ' + FN)
    else
      SetStatus(E, 'New buffer — Ctrl+S to save');
  end;
  E.FileName := FN;
  E.FileType := FileTypeFromName(FN);
  E.Modified := False;
  E.Row := 1; E.Col := 1;
  E.TopLine := 1; E.LeftCol := 1;
  E.UndoTop := 0;
end;

procedure SaveFile(var E: TEditor);
begin
  if E.FileName = '' then
  begin
    SetStatus(E, 'No filename set. Rename file first.', True);
    Exit;
  end;
  try
    E.Lines.SaveToFile(E.FileName);
    E.Modified := False;
    SetStatus(E, 'Saved: ' + E.FileName);
  except
    on Ex: Exception do
      SetStatus(E, 'Save error: ' + Ex.Message, True);
  end;
end;

{ ============================================================
  Editing operations
  ============================================================ }

procedure InsertChar(var E: TEditor; C: Char);
var S: string;
begin
  while E.Lines.Count < E.Row do E.Lines.Add('');
  S := E.Lines[E.Row - 1];
  PushUndo(E, ukLine, E.Row, S);
  Insert(C, S, E.Col);
  E.Lines[E.Row - 1] := S;
  Inc(E.Col);
  E.Modified := True;
end;

procedure InsertNewline(var E: TEditor);
var S, Before, After: string;
begin
  while E.Lines.Count < E.Row do E.Lines.Add('');
  S      := E.Lines[E.Row - 1];
  Before := Copy(S, 1, E.Col - 1);
  After  := Copy(S, E.Col, MaxInt);
  PushUndo(E, ukLine, E.Row, S);
  E.Lines[E.Row - 1] := Before;
  E.Lines.Insert(E.Row, After);
  PushUndo(E, ukInsertLine, E.Row + 1, After);
  Inc(E.Row);
  E.Col := 1;
  E.Modified := True;
end;

procedure DeleteLeft(var E: TEditor);
var S: string;
begin
  if (E.Col = 1) and (E.Row = 1) then Exit;
  if E.Col = 1 then
  begin
    PushUndo(E, ukLine, E.Row - 1, E.Lines[E.Row - 2]);
    PushUndo(E, ukDeleteLine, E.Row, E.Lines[E.Row - 1]);
    E.Col := Length(E.Lines[E.Row - 2]) + 1;
    E.Lines[E.Row - 2] := E.Lines[E.Row - 2] + E.Lines[E.Row - 1];
    E.Lines.Delete(E.Row - 1);
    Dec(E.Row);
  end
  else
  begin
    S := E.Lines[E.Row - 1];
    PushUndo(E, ukLine, E.Row, S);
    Delete(S, E.Col - 1, 1);
    E.Lines[E.Row - 1] := S;
    Dec(E.Col);
  end;
  E.Modified := True;
end;

procedure DeleteRight(var E: TEditor);
var S: string;
begin
  if E.Row > DocLen(E) then Exit;
  S := E.Lines[E.Row - 1];
  if E.Col > Length(S) then
  begin
    if E.Row >= DocLen(E) then Exit;
    PushUndo(E, ukLine, E.Row, S);
    PushUndo(E, ukDeleteLine, E.Row + 1, E.Lines[E.Row]);
    E.Lines[E.Row - 1] := S + E.Lines[E.Row];
    E.Lines.Delete(E.Row);
  end
  else
  begin
    PushUndo(E, ukLine, E.Row, S);
    Delete(S, E.Col, 1);
    E.Lines[E.Row - 1] := S;
  end;
  E.Modified := True;
end;

{ ============================================================
  Word navigation  (Option+Left / Option+Right on macOS)
  ============================================================ }

{ True if char is a "word" character }
function IsWordChar(C: Char): Boolean; inline;
begin
  Result := C in ['A'..'Z', 'a'..'z', '0'..'9', '_'];
end;

procedure MoveWordLeft(var E: TEditor);
var S: string; P: Integer;
begin
  if E.Row > DocLen(E) then Exit;
  S := E.Lines[E.Row - 1];
  P := E.Col - 1;          { convert to 0-based }

  { If at start of line, jump to end of previous line }
  if P <= 0 then
  begin
    if E.Row = 1 then Exit;
    Dec(E.Row);
    E.Col := Length(E.Lines[E.Row - 1]) + 1;
    AdjustViewport(E);
    Exit;
  end;

  { Skip whitespace / non-word chars to the left }
  while (P > 0) and not IsWordChar(S[P]) do Dec(P);
  { Skip word chars to the left }
  while (P > 0) and IsWordChar(S[P]) do Dec(P);

  E.Col := P + 1;           { back to 1-based }
  AdjustViewport(E);
end;

procedure MoveWordRight(var E: TEditor);
var S: string; P, Len_: Integer;
begin
  if E.Row > DocLen(E) then Exit;
  S    := E.Lines[E.Row - 1];
  Len_ := Length(S);
  P    := E.Col;           { 1-based, pointing at current char }

  if P > Len_ then
  begin
    { End of line: jump to start of next }
    if E.Row >= DocLen(E) then Exit;
    Inc(E.Row);
    E.Col := 1;
    AdjustViewport(E);
    Exit;
  end;

  { Skip word chars forward }
  while (P <= Len_) and IsWordChar(S[P]) do Inc(P);
  { Skip whitespace / non-word chars forward }
  while (P <= Len_) and not IsWordChar(S[P]) do Inc(P);

  E.Col := P;
  AdjustViewport(E);
end;

procedure DeleteWordLeft(var E: TEditor);
{ Option+Backspace: delete from cursor back to start of previous word }
var
  S   : string;
  P   : Integer;
  OldCol: Integer;
begin
  if (E.Row > DocLen(E)) or ((E.Col = 1) and (E.Row = 1)) then Exit;

  if E.Col = 1 then
  begin
    DeleteLeft(E);   { just join with previous line }
    Exit;
  end;

  S      := E.Lines[E.Row - 1];
  OldCol := E.Col;
  P      := E.Col - 1;   { 0-based scan position }

  { Skip whitespace left }
  while (P > 0) and not IsWordChar(S[P]) do Dec(P);
  { Skip word chars left }
  while (P > 0) and IsWordChar(S[P]) do Dec(P);

  PushUndo(E, ukLine, E.Row, S);
  Delete(S, P + 1, OldCol - P - 1);
  E.Lines[E.Row - 1] := S;
  E.Col      := P + 1;
  E.Modified := True;
  AdjustViewport(E);
end;

procedure DeleteWordRight(var E: TEditor);
{ Option+Delete: delete from cursor to end of next word }
var
  S   : string;
  P, Len_, EndPos: Integer;
begin
  if E.Row > DocLen(E) then Exit;
  S    := E.Lines[E.Row - 1];
  Len_ := Length(S);
  P    := E.Col;

  if P > Len_ then
  begin
    DeleteRight(E);   { join with next line }
    Exit;
  end;

  EndPos := P;
  { Skip word chars forward }
  while (EndPos <= Len_) and IsWordChar(S[EndPos]) do Inc(EndPos);
  { Skip non-word chars forward }
  while (EndPos <= Len_) and not IsWordChar(S[EndPos]) do Inc(EndPos);

  PushUndo(E, ukLine, E.Row, S);
  Delete(S, P, EndPos - P);
  E.Lines[E.Row - 1] := S;
  E.Modified := True;
end;

{ ============================================================
  Prompt helper (inline input in status bar)
  ============================================================ }

procedure PromptStr(var E: TEditor; const Prompt: string; out S: string);
var K: TEditorKey;
begin
  S := '';
  GotoXY(1, E.TH - 1);
  Write(BgHex(BG_STATUS) + FgHex(FG_BAR) + Bold + ' ' + Prompt + ResetAttr);
  ShowCursor;
  repeat
    K := ReadKey;
    case K.Kind of
      kkEnter  : Break;
      kkEscape : begin S := ''; Break; end;
      kkBackspace:
        if S <> '' then
        begin
          Delete(S, Length(S), 1);
          GotoXY(1, E.TH - 1);
          Write(BgHex(BG_STATUS) + FgHex(FG_BAR) + Bold);
          ClearToEOL;
          Write(' ' + Prompt + S + ResetAttr);
        end;
      kkChar:
      begin
        S := S + K.Ch;
        Write(K.Ch);
      end;
    end;
  until False;
end;

{ ============================================================
  Find
  ============================================================ }

procedure DoFind(var E: TEditor);
var
  Query: string;
  R, C : Integer;
  Found: Boolean;
begin
  PromptStr(E, 'Find: ', Query);
  if Query = '' then Exit;
  E.LastSearch := Query;
  Found := False;

  for R := E.Row to DocLen(E) do
  begin
    C := 1;
    if R = E.Row then C := E.Col + 1;
    C := PosEx(Query, E.Lines[R - 1], C);
    if C > 0 then
    begin
      E.Row := R; E.Col := C;
      Found := True; Break;
    end;
  end;

  if not Found then
    for R := 1 to E.Row do
    begin
      C := Pos(Query, E.Lines[R - 1]);
      if C > 0 then
      begin
        E.Row := R; E.Col := C;
        Found := True;
        SetStatus(E, 'Wrapped: ' + Query);
        Break;
      end;
    end;

  if Found then
  begin
    if E.StatusMsg = '' then SetStatus(E, 'Found: ' + Query);
    AdjustViewport(E);
  end
  else
    SetStatus(E, 'Not found: ' + Query, True);
end;

{ ============================================================
  Go to line
  ============================================================ }

procedure DoGotoLine(var E: TEditor);
var S: string; N: Integer;
begin
  PromptStr(E, 'Go to line: ', S);
  if S = '' then Exit;
  N := StrToIntDef(S, 0);
  if (N < 1) or (N > DocLen(E)) then
    SetStatus(E, Format('Line %d out of range (1..%d)', [N, DocLen(E)]), True)
  else
  begin
    E.Row := N; E.Col := 1;
    AdjustViewport(E);
    SetStatus(E, 'Line ' + IntToStr(N));
  end;
end;

{ ============================================================
  Rename / set filename
  ============================================================ }

procedure DoRename(var E: TEditor);
var S: string;
begin
  PromptStr(E, 'Save as: ', S);
  if S = '' then Exit;
  E.FileName := S;
  E.FileType := FileTypeFromName(S);
  SaveFile(E);
end;

{ ============================================================
  CTM Pull from inside the editor
  ============================================================ }

procedure DoCTMPull(var E: TEditor);
var
  P  : TProcess;
  SL : TStringList;
begin
  SetStatus(E, 'Running ctm pull…');
  Redraw(E);
  P  := TProcess.Create(nil);
  SL := TStringList.Create;
  try
    P.Executable := ParamStr(0);   { re-invoke ourselves with 'pull' }
    P.Parameters.Add('pull');
    P.Options := [poUsePipes, poStderrToOutPut];
    try
      P.Execute;
      SL.LoadFromStream(P.Output);
      P.WaitOnExit;
      if P.ExitCode = 0 then
        SetStatus(E, Format('ctm pull OK (%d lines)', [SL.Count]))
      else
        SetStatus(E, Format('ctm pull exited %d', [P.ExitCode]), True);
    except
      on Ex: Exception do
        SetStatus(E, 'ctm pull error: ' + Ex.Message, True);
    end;
  finally
    SL.Free; P.Free;
  end;
end;

{ ============================================================
  Git helpers
  ============================================================ }

procedure RefreshGitBranch(var E: TEditor);
var WorkDir: string;
begin
  if E.FileName <> '' then
    WorkDir := ExtractFileDir(E.FileName)
  else
    WorkDir := GetCurrentDir;
  E.GitClient.WorkDir := WorkDir;
  E.GitBranch := E.GitClient.CurrentBranch;
end;

{ Generic paged text overlay — shows Lines, waits for any key }
procedure ShowOverlay(var E: TEditor; const Title: string;
                      Lines: TStringList);
var
  K     : TEditorKey;
  I, Row: Integer;
  MaxH  : Integer;
  TopL  : Integer;
  Redraw_: Boolean;
begin
  MaxH   := E.TH - 3;
  TopL   := 0;
  Redraw_ := True;

  repeat
    if Redraw_ then
    begin
      ClearScreen;
      { Title bar }
      GotoXY(1, 1);
      Write(BgHex(BG_BAR) + FgHex(FG_BAR) + Bold +
            ' ' + Title + ResetAttr);
      { Content }
      Row := 2;
      for I := TopL to Min(TopL + MaxH - 1, Lines.Count - 1) do
      begin
        GotoXY(1, Row);
        ClearToEOL;
        Write(FgHex(FG_BAR) + Lines[I] + ResetAttr);
        Inc(Row);
      end;
      while Row <= E.TH - 1 do
      begin
        GotoXY(1, Row); ClearToEOL; Inc(Row);
      end;
      { Hint }
      GotoXY(1, E.TH);
      Write(BgHex(BG_BAR) + FgHex(FG_HINT));
      ClearToEOL;
      Write(Format(' PgUp/PgDn scroll  Q or Esc = close  (%d/%d lines) ',
                   [Min(TopL + MaxH, Lines.Count), Lines.Count]));
      Write(ResetAttr);
      Redraw_ := False;
    end;

    K := ReadKey;
    case K.Kind of
      kkPageDown, kkDown:
        if TopL + MaxH < Lines.Count then
        begin
          Inc(TopL, MaxH);
          Redraw_ := True;
        end;
      kkPageUp, kkUp:
        if TopL > 0 then
        begin
          Dec(TopL, MaxH);
          if TopL < 0 then TopL := 0;
          Redraw_ := True;
        end;
      kkChar:
        if UpCase(K.Ch) = 'Q' then Break;
      kkEscape: Break;
    end;
  until False;
end;

{ ---- F2: git status ---- }
procedure DoGitStatus(var E: TEditor);
var
  R  : TGitResult;
  SL : TStringList;
begin
  RefreshGitBranch(E);
  R  := E.GitClient.Status(False);   { full status }
  SL := TStringList.Create;
  try
    SL.Text := R.Output;
    ShowOverlay(E, 'git status  (branch: ' + E.GitBranch + ')', SL);
  finally
    SL.Free;
  end;
end;

{ ---- F3: git diff current file ---- }
procedure DoGitDiff(var E: TEditor);
var
  R  : TGitResult;
  SL : TStringList;
  FN : string;
begin
  if E.FileName <> '' then
    FN := ExtractFileName(E.FileName)
  else
    FN := '';
  R  := E.GitClient.Diff(FN, False);
  SL := TStringList.Create;
  try
    if R.Output = '' then
      SL.Add('(no changes)')
    else
      SL.Text := R.Output;
    ShowOverlay(E, 'git diff  ' + FN, SL);
  finally
    SL.Free;
  end;
end;

{ ---- F4: git log ---- }
procedure DoGitLog(var E: TEditor);
var
  R  : TGitResult;
  SL : TStringList;
begin
  R  := E.GitClient.Log(40, '--oneline');
  SL := TStringList.Create;
  try
    if R.Output = '' then SL.Add('(no commits yet)')
    else SL.Text := R.Output;
    ShowOverlay(E, 'git log  (last 40)', SL);
  finally
    SL.Free;
  end;
end;

{ ---- F5: git add + commit ---- }
procedure DoGitCommit(var E: TEditor);
var
  Msg : string;
  R   : TGitResult;
begin
  { Stage the current file (or all if unsaved new buffer) }
  if E.FileName <> '' then
    E.GitClient.Add(E.FileName)
  else
    E.GitClient.AddAll;

  PromptStr(E, 'Commit message: ', Msg);
  if Msg = '' then
  begin
    SetStatus(E, 'Commit cancelled.', True);
    Exit;
  end;

  R := E.GitClient.Commit(Msg, False);
  if R.OK then
  begin
    RefreshGitBranch(E);
    SetStatus(E, 'Committed: ' + Msg);
  end
  else
    SetStatus(E, 'Commit failed: ' + R.Output, True);
end;

{ ---- F6: git push ---- }
procedure DoGitPush(var E: TEditor);
var R: TGitResult;
begin
  SetStatus(E, 'Pushing…');
  Redraw(E);
  R := E.GitClient.Push;
  if R.OK then
    SetStatus(E, 'Pushed OK.')
  else
    SetStatus(E, 'Push failed: ' + R.Output, True);
end;

{ ---- F7: git branch list + checkout ---- }
procedure DoGitBranch(var E: TEditor);
var
  R   : TGitResult;
  SL  : TStringList;
  Msg : string;
begin
  R  := E.GitClient.ListBranches(False);
  SL := TStringList.Create;
  try
    SL.Text := R.Output;
    ShowOverlay(E, 'git branch  (current: ' + E.GitBranch + ')', SL);
  finally
    SL.Free;
  end;
  { Offer to checkout }
  PromptStr(E, 'Checkout branch (Enter = cancel): ', Msg);
  if Msg = '' then Exit;
  R := E.GitClient.Checkout(Msg, False);
  if R.OK then
  begin
    RefreshGitBranch(E);
    SetStatus(E, 'Checked out: ' + Msg);
  end
  else
    SetStatus(E, 'Checkout failed: ' + R.Output, True);
end;

{ ============================================================
  Help overlay
  ============================================================ }

procedure ShowHelp(var E: TEditor);
const
  H: array[0..33] of string = (
    '',
    '  CTM Editor — keyboard reference',
    '  ──────────────────────────────────────────────────────',
    '  Arrow keys          Move cursor',
    '  Home / End          Start / end of line',
    '  PgUp / PgDn         Scroll one page',
    '  Backspace / Delete  Delete char left / right',
    '  Enter               Insert newline',
    '',
    '  macOS  (Terminal.app / iTerm2)',
    '  ──────────────────────────────────────────────────────',
    '  Opt+Left / Opt+Right   Word left / right',
    '  Opt+Backspace          Delete word left',
    '  Opt+Delete             Delete word right',
    '  Cmd+Left  /  ^A        Line start',
    '  Cmd+Right /  ^E        Line end',
    '  Cmd+Up  / Cmd+Down     Page up / Page down',
    '',
    '  All platforms',
    '  ──────────────────────────────────────────────────────',
    '  Ctrl+S  Save       Ctrl+Q  Quit (prompts if unsaved)',
    '  Ctrl+Z  Undo       Ctrl+F  Find (wraps, Esc=cancel)',
    '  Ctrl+G  Go to ln   Ctrl+R  Rename / Save as …',
    '  Ctrl+N  New buf    Ctrl+P  ctm pull (Codeberg)',
    '  Ctrl+L  Redraw     F1      This help screen',
    '',
    '  Git integration  (branch shown in title bar)',
    '  ──────────────────────────────────────────────────────',
    '  F2   git status (full)',
    '  F3   git diff current file',
    '  F4   git log (last 40 commits)',
    '  F5   git add + commit (prompts for message)',
    '  F10  git push',
    '  F12  git branch list + checkout'
  );
var
  K: TEditorKey;
  I: Integer;
begin
  ClearScreen;
  for I := Low(H) to High(H) do
  begin
    GotoXY(1, I + 1);
    ClearToEOL;
    Write(FgHex('#f8f8f2') + H[I] + ResetAttr);
    if I + 1 >= E.TH - 1 then Break;
  end;
  GotoXY(1, E.TH);
  Write(BgHex(BG_BAR) + FgHex(FG_HINT) +
        '  Press any key to return to editor  ' + ResetAttr);
  K := ReadKey;
  if K.Kind = kkNone then ; { suppress warning }
end;

{ ============================================================
  Quit confirmation
  ============================================================ }

function ConfirmQuit(var E: TEditor): Boolean;
var K: TEditorKey;
begin
  Result := False;
  if not E.Modified then begin Result := True; Exit; end;
  GotoXY(1, E.TH - 1);
  Write(BgHex(BG_STATUS) + FgHex(FG_WARN) + Bold);
  ClearToEOL;
  Write(' Unsaved changes — quit anyway? [Y/N]  ');
  Write(ResetAttr);
  repeat
    K := ReadKey;
    if K.Kind = kkChar then begin Result := UpCase(K.Ch) = 'Y'; Exit; end;
    if K.Kind = kkEscape then Exit;
  until False;
end;

{ ============================================================
  Main editor loop
  ============================================================ }

procedure RunEditor(var E: TEditor);
var
  K   : TEditorKey;
  Quit: Boolean;
  I   : Integer;
begin
  Quit := False;
  Redraw(E);

  repeat
    E.StatusMsg := '';
    K := ReadKey;

    case K.Kind of

      { Navigation }
      kkUp:
      begin
        if E.Row > 1 then Dec(E.Row);
        ClampCursor(E);
      end;
      kkDown:
      begin
        if E.Row < DocLen(E) then Inc(E.Row);
        ClampCursor(E);
      end;
      kkLeft:
      begin
        if E.Col > 1 then Dec(E.Col)
        else if E.Row > 1 then
        begin
          Dec(E.Row);
          E.Col := Length(E.Lines[E.Row - 1]) + 1;
        end;
        AdjustViewport(E);
      end;
      kkRight:
      begin
        if E.Row <= DocLen(E) then
        begin
          if E.Col <= Length(E.Lines[E.Row - 1]) then Inc(E.Col)
          else if E.Row < DocLen(E) then begin Inc(E.Row); E.Col := 1; end;
        end;
        AdjustViewport(E);
      end;
      kkHome:  begin E.Col := 1; E.LeftCol := 1; end;
      kkEnd:
      begin
        if E.Row <= DocLen(E) then
          E.Col := Length(E.Lines[E.Row - 1]) + 1;
        AdjustViewport(E);
      end;
      kkPageUp:
      begin
        E.Row     := Clamp(E.Row - EditH(E), 1, Max(1, DocLen(E)));
        E.TopLine := Clamp(E.TopLine - EditH(E), 1, Max(1, DocLen(E)));
        ClampCursor(E);
      end;
      kkPageDown:
      begin
        E.Row     := Clamp(E.Row + EditH(E), 1, Max(1, DocLen(E)));
        E.TopLine := Clamp(E.TopLine + EditH(E), 1, Max(1, DocLen(E)));
        ClampCursor(E);
      end;

      { Editing }
      kkChar:         InsertChar(E, K.Ch);
      kkEnter:        InsertNewline(E);
      kkBackspace:    DeleteLeft(E);
      kkDelete:       DeleteRight(E);
      kkDelWordLeft:  DeleteWordLeft(E);   { Option+Backspace (macOS) }
      kkDelWordRight: DeleteWordRight(E);  { Option+Delete    (macOS) }
      kkWordLeft:     MoveWordLeft(E);     { Option+Left      (macOS) }
      kkWordRight:    MoveWordRight(E);    { Option+Right     (macOS) }
      kkTab:
        for I := 1 to TAB_SIZE do InsertChar(E, ' ');

      { Ctrl commands }
      kkCtrl:
        case UpCase(K.Ch) of
          'S': SaveFile(E);
          'Q': if ConfirmQuit(E) then Quit := True;
          'Z': DoUndo(E);
          'F': DoFind(E);
          'G': DoGotoLine(E);
          'R': DoRename(E);
          'P': DoCTMPull(E);
          'L': ;  { just redraws below }
          'N':
            if ConfirmQuit(E) then
            begin
              E.Lines.Clear; E.Lines.Add('');
              E.FileName := ''; E.FileType := '';
              E.Modified := False;
              E.Row := 1; E.Col := 1;
              E.TopLine := 1; E.LeftCol := 1;
              E.UndoTop := 0;
              SetStatus(E, 'New buffer.');
            end;
        end;

      kkF1: ShowHelp(E);
      kkF2: begin DoGitStatus(E);  ClearScreen; end;
      kkF3: begin DoGitDiff(E);    ClearScreen; end;
      kkF4: begin DoGitLog(E);     ClearScreen; end;
      kkF5: DoGitCommit(E);
      kkF10: DoGitPush(E);
      kkF12: begin DoGitBranch(E); ClearScreen; end;
      kkEscape: SetStatus(E, '');

    end; { case }

    if not Quit then
    begin
      ClampCursor(E);
      Redraw(E);
    end;

  until Quit;
end;

{ ============================================================
  Public entry point
  ============================================================ }

procedure OpenCTMEditor(const FileName: string);
var E: TEditor;
begin
  E.Lines      := TStringList.Create;
  E.GitClient  := TGitClient.Create;
  E.UndoTop    := 0;
  E.Modified   := False;
  E.Row := 1; E.Col := 1;
  E.TopLine := 1; E.LeftCol := 1;
  E.StatusMsg  := '';
  E.LastSearch := '';
  E.GitBranch  := '';

  LoadFile(E, FileName);
  RefreshGitBranch(E);   { detect branch from file location }
  GetTermSize(E.TW, E.TH);

  TermInit;
  try
    ClearScreen;
    RunEditor(E);
  finally
    TermDone;
    ClearScreen;
    ShowCursor;
    WriteLn('CTM Editor closed.');
    if E.FileName <> '' then
      WriteLn('File: ', E.FileName);
    if E.GitBranch <> '' then
      WriteLn('Branch: ', E.GitBranch);
  end;

  E.GitClient.Free;
  E.Lines.Free;
end;

end.
