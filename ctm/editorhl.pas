unit EditorHL;

{ ============================================================
  EditorHL — ANSI terminal syntax highlighter
  ------------------------------------------------------------
  Standalone unit (no SynEdit dependency) that tokenizes
  .ctm, .scm, and .kayte source lines and returns them as
  strings pre-painted with 24-bit ANSI colour escapes.

  Reuses the same keyword tables as CTMSynHighlighter and
  SchemeSynHighlighter but writes to stdout via TermUtils
  instead of setting TSynHighlighterAttributes.

  Usage
  -----
    uses EditorHL;

    var Painted := HighlightLine('let x = math.sqrt 9', 'ctm');
    Write(Painted);           // already has ANSI escapes

  FileType parameter
  ------------------
    'ctm'    — CTM language
    'kayte'  — Kayte language (BASIC-like, shares Kayte keywords)
    'scheme' — Scheme / Lisp
    ''       — plain text, no colouring
  ============================================================ }

{$mode objfpc}{$H+}

interface

uses SysUtils, TermUtils;

{ Highlight one source line; returns an ANSI-escaped string. }
function HighlightLine(const Line, FileType: string): string;

{ Detect file type from extension }
function FileTypeFromName(const FileName: string): string;

implementation

{ ============================================================
  Monokai colour palette (shared by all languages)
  ============================================================ }
const
  CK_PINK    = '#f92672';  // keywords / special forms
  CK_ORANGE  = '#fd971f';  // namespaces / builtins
  CK_CYAN    = '#66d9ef';  // plugin keywords / parens
  CK_GREEN   = '#a6e22e';  // operators / quote sugar
  CK_YELLOW  = '#e6db74';  // strings
  CK_PURPLE  = '#ae81ff';  // numbers / booleans
  CK_GREY    = '#75715e';  // comments
  CK_WHITE   = '#f8f8f2';  // identifiers / symbols
  CK_BGBAR   = '#272822';  // title/status bar background
  CK_BGSEL   = '#49483e';  // selected line background

{ ============================================================
  Keyword tables (mirrors CTMSynHighlighter + SchemeSynHighlighter)
  ============================================================ }

const
  CTMCoreKW: array[0..5] of string = (
    'let','print','if','end','pull','update'
  );
  CTMNamespaces: array[0..4] of string = (
    'math','str','file','net','scheme'
  );

  { Plugin keywords are identified by the namespace-state machine;
    no separate lookup table needed in the terminal highlighter. }

  SchemeSpecialForms: array[0..21] of string = (
    'define','set!','lambda','if','cond','case','and','or',
    'when','unless','begin','do','let','let*','letrec',
    'quote','quasiquote','unquote','unquote-splicing',
    'delay','force','call/cc'
  );
  SchemeBuiltins: array[0..60] of string = (
    '+','-','*','/','abs','quotient','remainder','modulo',
    'expt','sqrt','floor','ceiling','truncate','round','max','min',
    'gcd','lcm','exact->inexact','inexact->exact',
    '=','<','>','<=','>=','not',
    'cons','car','cdr','cadr','caddr','list','length','append',
    'reverse','list-tail','list-ref','map','for-each','apply','filter',
    'null?','pair?','number?','integer?','string?','symbol?',
    'boolean?','procedure?','zero?','positive?','negative?',
    'even?','odd?','eq?','equal?',
    'display','write','newline','read-line','error'
  );

  KayteKW: array[0..26] of string = (
    'print','show','if','then','end','sub','function','dim','as',
    'else','elseif','endif','select','case','while','wend','for',
    'next','to','step','redim','call','goto','gosub','return',
    'input','hide'
  );

{ ============================================================
  Helper — colour a fragment and append to Result
  ============================================================ }

procedure Append(var R: string; const S, Color: string;
                 IsBold: Boolean = False; IsItalic: Boolean = False);
begin
  if S = '' then Exit;
  R := R + FgHex(Color);
  if IsBold   then R := R + Bold;
  if IsItalic then R := R + Italic;
  R := R + S + ResetAttr;
end;

{ ============================================================
  Keyword lookup helpers
  ============================================================ }

function InArr(const S: string; const A: array of string): Boolean;
var I: Integer;
begin
  for I := Low(A) to High(A) do
    if SameText(S, A[I]) then Exit(True);
  Result := False;
end;

function InArrCS(const S: string; const A: array of string): Boolean;
var I: Integer;
begin
  for I := Low(A) to High(A) do
    if S = A[I] then Exit(True);
  Result := False;
end;

{ ============================================================
  CTM tokeniser
  ============================================================ }

type
  TCTMState = (csNormal, csAfterNS, csAfterDot);

function HighlightCTM(const Line: string): string;
var
  P, Start, Len: Integer;
  State : TCTMState;
  Word  : string;
  C     : Char;
begin
  Result := '';
  P      := 1;
  Len    := Length(Line);
  State  := csNormal;

  while P <= Len do
  begin
    C := Line[P];

    { Comment: # to EOL }
    if C = '#' then
    begin
      Append(Result, Copy(Line, P, Len - P + 1), CK_GREY, False, True);
      Break;
    end;

    { String literal }
    if C = '"' then
    begin
      Start := P;
      Inc(P);
      while P <= Len do
      begin
        if (Line[P] = '\') and (P < Len) then
          Inc(P, 2)
        else if Line[P] = '"' then
        begin
          Inc(P);
          Break;
        end
        else
          Inc(P);
      end;
      Append(Result, Copy(Line, Start, P - Start), CK_YELLOW);
      State := csNormal;
      Continue;
    end;

    { Number }
    if C in ['0'..'9'] then
    begin
      Start := P;
      while (P <= Len) and (Line[P] in ['0'..'9','.']) do Inc(P);
      Append(Result, Copy(Line, Start, P - Start), CK_PURPLE);
      Continue;
    end;

    { Whitespace }
    if C in [' ', #9] then
    begin
      Start := P;
      while (P <= Len) and (Line[P] in [' ', #9]) do Inc(P);
      Result := Result + Copy(Line, Start, P - Start);  { no colour }
      if State = csAfterNS then State := csNormal;
      Continue;
    end;

    { Dot — separator between namespace and plugin keyword }
    if C = '.' then
    begin
      if State = csAfterNS then
      begin
        Append(Result, '.', CK_GREEN);
        State := csAfterDot;
      end
      else
      begin
        Append(Result, '.', CK_GREEN);
        State := csNormal;
      end;
      Inc(P);
      Continue;
    end;

    { Operators }
    if C in ['=','+','-','*','/','(',')',',','[',']'] then
    begin
      Append(Result, C, CK_GREEN);
      Inc(P);
      State := csNormal;
      Continue;
    end;

    { Identifier or keyword }
    if C in ['A'..'Z','a'..'z','_'] then
    begin
      Start := P;
      while (P <= Len) and (Line[P] in ['A'..'Z','a'..'z','0'..'9','_']) do
        Inc(P);
      Word := Copy(Line, Start, P - Start);

      if State = csAfterDot then
      begin
        Append(Result, Word, CK_CYAN);
        State := csNormal;
      end
      else if InArr(Word, CTMCoreKW) then
      begin
        Append(Result, Word, CK_PINK, True);
        State := csNormal;
      end
      else if InArr(Word, CTMNamespaces) and (P <= Len) and (Line[P] = '.') then
      begin
        Append(Result, Word, CK_ORANGE, True);
        State := csAfterNS;
      end
      else
      begin
        Append(Result, Word, CK_WHITE);
        State := csNormal;
      end;
      Continue;
    end;

    { Anything else }
    Result := Result + C;
    Inc(P);
    State := csNormal;
  end;
end;

{ ============================================================
  Scheme tokeniser
  ============================================================ }

function HighlightScheme(const Line: string): string;
var
  P, Start, Len: Integer;
  C   : Char;
  Word: string;

  function IsDelim(Ch: Char): Boolean;
  begin
    Result := Ch in [' ',#9,'(',')','"',';',',','`','''','[',']'];
  end;

begin
  Result := '';
  P      := 1;
  Len    := Length(Line);

  while P <= Len do
  begin
    C := Line[P];

    { ; comment }
    if C = ';' then
    begin
      Append(Result, Copy(Line, P, Len - P + 1), CK_GREY, False, True);
      Break;
    end;

    { String literal (single line; multi-line state kept by editor) }
    if C = '"' then
    begin
      Start := P;
      Inc(P);
      while P <= Len do
      begin
        if (Line[P] = '\') and (P < Len) then
          Inc(P, 2)
        else if Line[P] = '"' then
        begin
          Inc(P);
          Break;
        end
        else
          Inc(P);
      end;
      Append(Result, Copy(Line, Start, P - Start), CK_YELLOW);
      Continue;
    end;

    { Whitespace }
    if C in [' ', #9] then
    begin
      Result := Result + C;
      Inc(P);
      Continue;
    end;

    { Parentheses / brackets }
    if C in ['(',')','{','}','[',']'] then
    begin
      Append(Result, C, CK_CYAN, True);
      Inc(P);
      Continue;
    end;

    { Quote sugar: '  `  ,@  , }
    if C in ['''','`',','] then
    begin
      Start := P;
      if (C = ',') and (P < Len) and (Line[P+1] = '@') then
        Inc(P, 2)
      else
        Inc(P);
      Append(Result, Copy(Line, Start, P - Start), CK_GREEN, True);
      Continue;
    end;

    { # literals: #t #f #true #false #b #o #x #d }
    if C = '#' then
    begin
      Start := P;
      Inc(P);
      if P <= Len then
      begin
        if Line[P] in ['t','f','T','F'] then
        begin
          Inc(P);
          while (P <= Len) and (Line[P] in ['a'..'z','A'..'Z']) do Inc(P);
          Append(Result, Copy(Line, Start, P - Start), CK_PURPLE, True);
        end
        else if Line[P] in ['b','o','x','d','e','i','B','O','X','D','E','I'] then
        begin
          Inc(P);
          while (P <= Len) and (Line[P] in ['0'..'9','a'..'f','A'..'F','+','-','.']) do Inc(P);
          Append(Result, Copy(Line, Start, P - Start), CK_PURPLE);
        end
        else
          Result := Result + Copy(Line, Start, P - Start);
      end;
      Continue;
    end;

    { Number }
    if (C in ['0'..'9']) or
       ((C in ['+','-']) and (P < Len) and (Line[P+1] in ['0'..'9','.'])) then
    begin
      Start := P;
      Inc(P);
      while (P <= Len) and (Line[P] in ['0'..'9','.','e','E','+','-']) do Inc(P);
      Append(Result, Copy(Line, Start, P - Start), CK_PURPLE);
      Continue;
    end;

    { Symbol / identifier — anything up to a delimiter }
    if not IsDelim(C) then
    begin
      Start := P;
      while (P <= Len) and not IsDelim(Line[P]) do Inc(P);
      Word := Copy(Line, Start, P - Start);

      if InArrCS(Word, SchemeSpecialForms) then
        Append(Result, Word, CK_PINK, True)
      else if InArrCS(Word, SchemeBuiltins) then
        Append(Result, Word, CK_ORANGE)
      else
        Append(Result, Word, CK_WHITE);
      Continue;
    end;

    Result := Result + C;
    Inc(P);
  end;
end;

{ ============================================================
  Kayte tokeniser (BASIC-like)
  ============================================================ }

function HighlightKayte(const Line: string): string;
var
  P, Start, Len: Integer;
  C    : Char;
  Word : string;
begin
  Result := '';
  P      := 1;
  Len    := Length(Line);

  while P <= Len do
  begin
    C := Line[P];

    { ' comment }
    if C = '''' then
    begin
      Append(Result, Copy(Line, P, Len - P + 1), CK_GREY, False, True);
      Break;
    end;

    { String }
    if C = '"' then
    begin
      Start := P;
      Inc(P);
      while (P <= Len) and (Line[P] <> '"') do Inc(P);
      if P <= Len then Inc(P);
      Append(Result, Copy(Line, Start, P - Start), CK_YELLOW);
      Continue;
    end;

    { Whitespace }
    if C in [' ', #9] then
    begin
      Result := Result + C;
      Inc(P);
      Continue;
    end;

    { Number }
    if C in ['0'..'9'] then
    begin
      Start := P;
      while (P <= Len) and (Line[P] in ['0'..'9','.']) do Inc(P);
      Append(Result, Copy(Line, Start, P - Start), CK_PURPLE);
      Continue;
    end;

    { Operators }
    if C in ['=','<','>','+','-','*','/','(',')','&',',','.'] then
    begin
      Append(Result, C, CK_GREEN);
      Inc(P);
      Continue;
    end;

    { Word }
    if C in ['A'..'Z','a'..'z','_'] then
    begin
      Start := P;
      while (P <= Len) and (Line[P] in ['A'..'Z','a'..'z','0'..'9','_']) do Inc(P);
      Word := Copy(Line, Start, P - Start);

      if InArr(Word, KayteKW) then
        Append(Result, Word, CK_PINK, True)
      else if SameText(Word, 'REM') then
      begin
        Append(Result, Copy(Line, Start, Len - Start + 1), CK_GREY, False, True);
        Break;
      end
      else if SameText(Word, 'TRUE') or SameText(Word, 'FALSE') then
        Append(Result, Word, CK_PURPLE, True)
      else
        Append(Result, Word, CK_WHITE);
      Continue;
    end;

    Result := Result + C;
    Inc(P);
  end;
end;

{ ============================================================
  Public API
  ============================================================ }

function HighlightLine(const Line, FileType: string): string;
begin
  case LowerCase(FileType) of
    'ctm'           : Result := HighlightCTM(Line);
    'scm', 'scheme' : Result := HighlightScheme(Line);
    'kayte'         : Result := HighlightKayte(Line);
    else              Result := Line;
  end;
end;

function FileTypeFromName(const FileName: string): string;
var Ext: string;
begin
  Ext := LowerCase(ExtractFileExt(FileName));
  case Ext of
    '.ctm'         : Result := 'ctm';
    '.scm', '.ss'  : Result := 'scheme';
    '.kayte', '.ky': Result := 'kayte';
    else             Result := '';
  end;
end;

end.
