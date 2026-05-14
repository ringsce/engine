program buildxprj;

(* ============================================================
  buildxprj — Project build tool for .kayte / .ctm files
  ------------------------------------------------------------
  Usage:
    buildxprj                        read build.xprj in CWD
    buildxprj myproject.xprj         explicit project file
    buildxprj [file] build           run the default target
    buildxprj [file] run             run the project entry point
    buildxprj [file] clean           remove build outputs
    buildxprj [file] test            run test suite target
    buildxprj [file] list            list all targets
    buildxprj [file] <targetname>    run a named target
    buildxprj init <name>            scaffold a new project
    buildxprj version                print tool version
    buildxprj help                   print help

  .xprj file format
  -----------------
    project MyApp {
        version:     "1.0.0"
        description: "My Kayte application"
        author:      "Pedro"
        entry:       "src/main.kayte"
        interpreter: "kaytec"
        output:      "bin/myapp"
    }

    set KAYTEC = "kaytec"
    set SRC    = "src"

    target build {
        description: "Compile the project"
        run: "${KAYTEC} ${SRC}/main.kayte"
    }

    target run {
        description: "Run the application"
        depends: build
        run: "${KAYTEC} ${SRC}/main.kayte"
    }

    target test {
        description: "Run tests"
        run: "${KAYTEC} tests/run_tests.kayte"
        run: "${KAYTEC} tests/unit_tests.ctm"
    }

    target clean {
        description: "Remove build outputs"
        delete: "bin/"
        delete: "build/"
    }

    target package {
        description: "Create distribution archive"
        depends: build
        shell: "tar czf myapp.tar.gz bin/ LICENSE README.md"
    }
  ============================================================ *)

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, Process, StrUtils;

const
  TOOL_NAME    = 'buildxprj';
  TOOL_VERSION = '1.0.0';
  DEFAULT_FILE = 'build.xprj';

(* ============================================================
  Data types
  ============================================================ *)
const
  MAX_RUNS     = 64;
  MAX_DELETES  = 32;
  MAX_TARGETS  = 64;
  MAX_DEPS     = 16;
  MAX_VARS     = 64;

type
  TXTarget = record
    Name        : string;
    Description : string;
    Runs        : array[0..MAX_RUNS - 1] of string;
    RunCount    : Integer;
    Deletes     : array[0..MAX_DELETES - 1] of string;
    DeleteCount : Integer;
    Shells      : array[0..MAX_RUNS - 1] of string;
    ShellCount  : Integer;
    Deps        : array[0..MAX_DEPS - 1] of string;
    DepCount    : Integer;
    Echo        : Boolean;
  end;

  TXVariable = record
    Key   : string;
    Value : string;
  end;

  TXProject = record
    Name        : string;
    Version     : string;
    Description : string;
    Author      : string;
    Entry       : string;
    Interpreter : string;
    Output      : string;
    Targets     : array[0..MAX_TARGETS - 1] of TXTarget;
    TargetCount : Integer;
    Vars        : array[0..MAX_VARS - 1] of TXVariable;
    VarCount    : Integer;
  end;

(* ============================================================
  Colour output
  ============================================================ *)
const
  CLR_RESET  = #27'[0m';
  CLR_BOLD   = #27'[1m';
  CLR_RED    = #27'[31m';
  CLR_GREEN  = #27'[32m';
  CLR_YELLOW = #27'[33m';
  CLR_CYAN   = #27'[36m';
  CLR_GRAY   = #27'[90m';

procedure PrintInfo(const S: string);
begin
  WriteLn(CLR_CYAN + '>>>' + CLR_RESET + ' ' + S);
end;

procedure PrintOK(const S: string);
begin WriteLn(CLR_GREEN + '  ✓' + CLR_RESET + ' ' + S); end;

procedure PrintWarn(const S: string);
begin WriteLn(CLR_YELLOW + '  !' + CLR_RESET + ' ' + S); end;

procedure PrintError(const S: string);
begin WriteLn(CLR_RED + '  ✗' + CLR_RESET + ' ' + S); end;

procedure PrintStep(const S: string);
begin WriteLn(CLR_GRAY + '    $' + CLR_RESET + ' ' + S); end;

(* ============================================================
  Variable expansion:  ${VAR}  →  value
  ============================================================ *)
function ExpandVars(const S: string; const Proj: TXProject): string;
var
  I, J  : Integer;
  Key   : string;
  Found : Boolean;
  K     : Integer;
  Res   : string;
  EnvVal: string;
begin
  Res := S;
  (* Replace ${VAR} *)
  I := 1;
  while I <= Length(Res) do
  begin
    if (Res[I] = '$') and (I < Length(Res)) and (Res[I+1] = '{') then
    begin
      J := I + 2;
      while (J <= Length(Res)) and (Res[J] <> '}') do Inc(J);
      if Res[J] = '}' then
      begin
        Key := Copy(Res, I + 2, J - I - 2);
        Found := False;
        (* Search project variables first *)
        for K := 0 to Proj.VarCount - 1 do
          if Proj.Vars[K].Key = Key then
          begin
            Res := Copy(Res, 1, I-1) + Proj.Vars[K].Value + Copy(Res, J+1, MaxInt);
            Found := True;
            Break;
          end;
        (* Then built-in project fields *)
        if not Found then
        begin
          if Key = 'NAME'        then Res := Copy(Res,1,I-1)+Proj.Name+Copy(Res,J+1,MaxInt)
          else if Key = 'VERSION'     then Res := Copy(Res,1,I-1)+Proj.Version+Copy(Res,J+1,MaxInt)
          else if Key = 'ENTRY'       then Res := Copy(Res,1,I-1)+Proj.Entry+Copy(Res,J+1,MaxInt)
          else if Key = 'INTERPRETER' then Res := Copy(Res,1,I-1)+Proj.Interpreter+Copy(Res,J+1,MaxInt)
          else if Key = 'OUTPUT'      then Res := Copy(Res,1,I-1)+Proj.Output+Copy(Res,J+1,MaxInt)
          else
          begin
            (* Try environment variable *)
            EnvVal := GetEnvironmentVariable(Key);
            if EnvVal <> '' then
              Res := Copy(Res,1,I-1)+EnvVal+Copy(Res,J+1,MaxInt)
          end;
        end;
        (* Don't advance — re-scan in case of nested vars *)
      end
      else
        Inc(I);
    end
    else
      Inc(I);
  end;
  Result := Res;
end;

(* ============================================================
  .xprj lexer
  ============================================================ *)
type
  TXTokKind = (
    xtEOF, xtIdent, xtString, xtLBrace, xtRBrace, xtColon, xtEquals
  );

  TXTok = record
    Kind  : TXTokKind;
    Value : string;
  end;

  TXLexer = class
  private
    FSrc : string;
    FPos : Integer;
    function  Ch: Char;
    procedure Adv;
    procedure SkipWS;
  public
    LineNo : Integer;
    constructor Create(const Src: string);
    function    Next: TXTok;
    function    Peek: TXTok;
  private
    FSaved    : TXTok;
    FHasSaved : Boolean;
  end;

constructor TXLexer.Create(const Src: string);
begin
  FSrc := Src; FPos := 1; LineNo := 1; FHasSaved := False;
end;

function TXLexer.Ch: Char;
begin
  if FPos <= Length(FSrc) then Result := FSrc[FPos] else Result := #0;
end;

procedure TXLexer.Adv;
begin
  if (FPos <= Length(FSrc)) and (FSrc[FPos] = #10) then Inc(LineNo);
  Inc(FPos);
end;

procedure TXLexer.SkipWS;
begin
  while Ch in [' ', #9, #10, #13] do Adv;
  (* Line comments: # or // *)
  if (Ch = '#') or
     ((Ch = '/') and (FPos < Length(FSrc)) and (FSrc[FPos+1] = '/')) then
  begin
    while not (Ch in [#0, #10, #13]) do Adv;
    SkipWS;
  end;
  (* Block comments: /* ... */ *)
  if (Ch = '/') and (FPos < Length(FSrc)) and (FSrc[FPos+1] = '*') then
  begin
    Adv; Adv;
    while (Ch <> #0) and not ((Ch = '*') and (FPos < Length(FSrc)) and (FSrc[FPos+1] = '/')) do
      Adv;
    if Ch <> #0 then begin Adv; Adv; end;
    SkipWS;
  end;
end;

function TXLexer.Next: TXTok;
var T: string;
begin
  if FHasSaved then
  begin
    Result := FSaved;
    FHasSaved := False;
    Exit;
  end;

  SkipWS;
  Result.Value := '';

  if Ch = #0 then begin Result.Kind := xtEOF; Exit; end;
  if Ch = '{' then begin Result.Kind := xtLBrace; Result.Value := '{'; Adv; Exit; end;
  if Ch = '}' then begin Result.Kind := xtRBrace; Result.Value := '}'; Adv; Exit; end;
  if Ch = ':' then begin Result.Kind := xtColon;  Result.Value := ':'; Adv; Exit; end;
  if Ch = '=' then begin Result.Kind := xtEquals; Result.Value := '='; Adv; Exit; end;

  if Ch = '"' then
  begin
    Adv; T := '';
    while (Ch <> #0) and (Ch <> '"') do
    begin
      if (Ch = '\') and (FPos < Length(FSrc)) then
      begin
        Adv;
        case Ch of
          'n': T := T + #10;
          't': T := T + #9;
          'r': T := T + #13;
          else T := T + Ch;
        end;
      end
      else T := T + Ch;
      Adv;
    end;
    if Ch = '"' then Adv;
    Result.Kind := xtString; Result.Value := T;
    Exit;
  end;

  (* Unquoted value — read to end of line or # comment *)
  if Ch in ['A'..'Z','a'..'z','_','0'..'9','.','/','-','$','{','}','@','~','!','%','^','&','*','(',')','+',',','[',']','<','>','?'] then
  begin
    T := '';
    while not (Ch in [#0, #10, #13, ':', '{', '}', '=']) do
    begin
      if (Ch = '#') or ((Ch = '/') and (FPos < Length(FSrc)) and (FSrc[FPos+1] = '/')) then Break;
      T := T + Ch;
      Adv;
    end;
    Result.Kind := xtIdent; Result.Value := TrimRight(T);
    Exit;
  end;

  Adv;
  Result := Next;
end;

function TXLexer.Peek: TXTok;
begin
  if not FHasSaved then
  begin
    FSaved    := Next;
    FHasSaved := True;
  end;
  Result := FSaved;
end;

(* ============================================================
  .xprj parser
  ============================================================ *)

procedure ParseError(Lex: TXLexer; const Msg: string);
begin
  WriteLn(CLR_RED + 'Parse error' + CLR_RESET +
          ' (line ' + IntToStr(Lex.LineNo) + '): ' + Msg);
  Halt(1);
end;

function ReadValue(Lex: TXLexer): string;
var Tok: TXTok;
begin
  Tok := Lex.Next;
  if Tok.Kind = xtColon then Tok := Lex.Next;
  if Tok.Kind = xtEquals then Tok := Lex.Next;
  Result := Tok.Value;
end;

procedure ParseTarget(Lex: TXLexer; var T: TXTarget; const Proj: TXProject);
var
  Tok    : TXTok;
  Prop   : string;
  Val    : string;
  Parts  : TStringArray;
  Part   : string;
  Trimmed: string;
  I      : Integer;
begin
  T.RunCount    := 0;
  T.DeleteCount := 0;
  T.ShellCount  := 0;
  T.DepCount    := 0;
  T.Echo        := True;

  (* Consume '{' *)
  Tok := Lex.Next;
  if Tok.Kind <> xtLBrace then ParseError(Lex, 'Expected "{" after target name');

  Tok := Lex.Next;
  while (Tok.Kind <> xtRBrace) and (Tok.Kind <> xtEOF) do
  begin
    if Tok.Kind = xtIdent then
    begin
      Prop := LowerCase(Tok.Value);

      if Prop = 'description' then
        T.Description := ReadValue(Lex)
      else if Prop = 'echo' then
        T.Echo := LowerCase(ReadValue(Lex)) <> 'false'
      else if Prop = 'run' then
      begin
        if T.RunCount < MAX_RUNS then
        begin
          T.Runs[T.RunCount] := ExpandVars(ReadValue(Lex), Proj);
          Inc(T.RunCount);
        end;
      end
      else if Prop = 'shell' then
      begin
        if T.ShellCount < MAX_RUNS then
        begin
          T.Shells[T.ShellCount] := ExpandVars(ReadValue(Lex), Proj);
          Inc(T.ShellCount);
        end;
      end
      else if Prop = 'delete' then
      begin
        if T.DeleteCount < MAX_DELETES then
        begin
          T.Deletes[T.DeleteCount] := ExpandVars(ReadValue(Lex), Proj);
          Inc(T.DeleteCount);
        end;
      end
      else if Prop = 'depends' then
      begin
        (* depends can be a comma-separated list or repeated *)
        Val   := ReadValue(Lex);
        Parts := Val.Split([',', ' ']);
        for I := 0 to Length(Parts) - 1 do
        begin
          Trimmed := Trim(Parts[I]);
          if (Trimmed <> '') and (T.DepCount < MAX_DEPS) then
          begin
            T.Deps[T.DepCount] := Trimmed;
            Inc(T.DepCount);
          end;
        end;
      end
      else
        ReadValue(Lex); (* skip unknown property *)
    end;
    Tok := Lex.Next;
  end;
end;

function ParseProject(const FileName: string): TXProject;
var
  SL    : TStringList;
  Lex   : TXLexer;
  Tok   : TXTok;
  Sect  : string;
  TName : string;
  I     : Integer;
  Prop  : string;
  VKey  : string;
  VVal  : string;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.Interpreter := 'kaytec';
  Result.Version     := '0.1.0';
  Result.Output      := 'bin/output';

  if not FileExists(FileName) then
  begin
    PrintError('Project file not found: ' + FileName);
    Halt(1);
  end;

  SL := TStringList.Create;
  try
    SL.LoadFromFile(FileName);
    Lex := TXLexer.Create(SL.Text);
    try
      Tok := Lex.Next;
      while Tok.Kind <> xtEOF do
      begin
        if Tok.Kind = xtIdent then
        begin
          Sect := LowerCase(Tok.Value);

          if Sect = 'project' then
          begin
            (* project <name> { ... } *)
            Tok := Lex.Next;
            if Tok.Kind = xtIdent then Result.Name := Tok.Value;
            Tok := Lex.Next; (* { *)
            if Tok.Kind <> xtLBrace then ParseError(Lex, 'Expected "{" after project name');
            Tok := Lex.Next;
            while (Tok.Kind <> xtRBrace) and (Tok.Kind <> xtEOF) do
            begin
              if Tok.Kind = xtIdent then
              begin
                Prop := LowerCase(Tok.Value);
                if Prop = 'version'     then Result.Version     := ReadValue(Lex)
                else if Prop = 'description' then Result.Description := ReadValue(Lex)
                else if Prop = 'author'      then Result.Author      := ReadValue(Lex)
                else if Prop = 'entry'       then Result.Entry       := ReadValue(Lex)
                else if Prop = 'interpreter' then Result.Interpreter := ReadValue(Lex)
                else if Prop = 'output'      then Result.Output      := ReadValue(Lex)
                else ReadValue(Lex);
              end;
              Tok := Lex.Next;
            end;
          end

          else if Sect = 'set' then
          begin
            (* set VARNAME = "value"  or  set VARNAME "value" *)
            Tok := Lex.Next;
            VKey := Tok.Value;
            Tok := Lex.Next;
            VVal := '';
            if Tok.Kind = xtEquals then Tok := Lex.Next;
            VVal := Tok.Value;
            if Result.VarCount < MAX_VARS then
            begin
              Result.Vars[Result.VarCount].Key   := VKey;
              Result.Vars[Result.VarCount].Value := VVal;
              Inc(Result.VarCount);
            end;
          end

          else if Sect = 'target' then
          begin
            (* target <name> { ... } *)
            Tok := Lex.Next;
            TName := Tok.Value;
            if Result.TargetCount < MAX_TARGETS then
            begin
              I := Result.TargetCount;
              FillChar(Result.Targets[I], SizeOf(TXTarget), 0);
              Result.Targets[I].Name := TName;
              ParseTarget(Lex, Result.Targets[I], Result);
              Inc(Result.TargetCount);
            end;
          end

          else
            ReadValue(Lex); (* skip unknown top-level *)
        end;
        Tok := Lex.Next;
      end;
    finally
      Lex.Free;
    end;
  finally
    SL.Free;
  end;
end;

(* ============================================================
  Command runner
  ============================================================ *)

function RunShellCmd(const Cmd: string; Echo: Boolean): Integer;
var
  P   : TProcess;
  Buf : array[0..4095] of Byte;
  N   : LongInt;
begin
  FillChar(Buf, SizeOf(Buf), 0);
  if Echo then PrintStep(Cmd);
  P := TProcess.Create(nil);
  try
    P.Options    := [poUsePipes, poStderrToOutPut, poWaitOnExit];
    P.Executable := '/bin/sh';
    P.Parameters.Add('-c');
    P.Parameters.Add(Cmd);
    P.Execute;
    repeat
      N := P.Output.Read(Buf, SizeOf(Buf));
      if N > 0 then Write(Copy(PChar(@Buf[0]), 1, N));
    until N = 0;
    Result := P.ExitCode;
  finally
    P.Free;
  end;
end;

procedure DeletePath(const Path: string);
var
  SL : TStringList;
  SR : TSearchRec;
  F  : string;
  I  : Integer;
begin
  PrintStep('delete ' + Path);
  if DirectoryExists(Path) then
  begin
    SL := TStringList.Create;
    try
      if FindFirst(IncludeTrailingPathDelimiter(Path) + '*', faAnyFile, SR) = 0 then
      begin
        repeat
          if (SR.Name <> '.') and (SR.Name <> '..') then
            SL.Add(IncludeTrailingPathDelimiter(Path) + SR.Name);
        until FindNext(SR) <> 0;
        FindClose(SR);
      end;
      for I := 0 to SL.Count - 1 do
      begin
        F := SL[I];
        if DirectoryExists(F) then DeletePath(F)
        else DeleteFile(F);
      end;
    finally
      SL.Free;
    end;
    RemoveDir(Path);
  end
  else if FileExists(Path) then
    DeleteFile(Path);
end;

(* ============================================================
  Target execution
  ============================================================ *)

var
  GExecuted: array[0..MAX_TARGETS - 1] of string;
  GExecCount: Integer = 0;

function AlreadyExecuted(const Name: string): Boolean;
var I: Integer;
begin
  for I := 0 to GExecCount - 1 do
    if GExecuted[I] = Name then Exit(True);
  Result := False;
end;

procedure MarkExecuted(const Name: string);
begin
  if GExecCount < MAX_TARGETS then
  begin
    GExecuted[GExecCount] := Name;
    Inc(GExecCount);
  end;
end;

function FindTarget(const Proj: TXProject; const Name: string): Integer;
var I: Integer;
begin
  for I := 0 to Proj.TargetCount - 1 do
    if Proj.Targets[I].Name = Name then Exit(I);
  Result := -1;
end;

procedure RunTarget(const Proj: TXProject; const Name: string); forward;

procedure RunTarget(const Proj: TXProject; const Name: string);
var
  Idx  : Integer;
  T    : TXTarget;
  I    : Integer;
  Ret  : Integer;
  Desc : string;
  Cmd  : string;
begin
  if AlreadyExecuted(Name) then Exit;
  MarkExecuted(Name);

  Idx := FindTarget(Proj, Name);
  if Idx < 0 then
  begin
    PrintError('Target not found: ' + Name);
    Halt(1);
  end;

  T := Proj.Targets[Idx];

  (* Run dependencies first *)
  for I := 0 to T.DepCount - 1 do
    RunTarget(Proj, T.Deps[I]);

  (* Banner *)
  Desc := T.Description;
  if Desc = '' then Desc := Name;
  PrintInfo(CLR_BOLD + Name + CLR_RESET + '  ' + CLR_GRAY + Desc + CLR_RESET);

  (* Execute run: commands *)
  for I := 0 to T.RunCount - 1 do
  begin
    Cmd := ExpandVars(T.Runs[I], Proj);
    Ret := RunShellCmd(Cmd, T.Echo);
    if Ret <> 0 then
    begin
      PrintError('Command failed (exit ' + IntToStr(Ret) + '): ' + Cmd);
      Halt(Ret);
    end;
  end;

  (* Execute shell: commands *)
  for I := 0 to T.ShellCount - 1 do
  begin
    Cmd := ExpandVars(T.Shells[I], Proj);
    Ret := RunShellCmd(Cmd, T.Echo);
    if Ret <> 0 then
    begin
      PrintError('Shell command failed (exit ' + IntToStr(Ret) + '): ' + Cmd);
      Halt(Ret);
    end;
  end;

  (* Execute delete: paths *)
  for I := 0 to T.DeleteCount - 1 do
    DeletePath(ExpandVars(T.Deletes[I], Proj));

  PrintOK(Name + ' done');
end;

(* ============================================================
  Scaffold a new project
  ============================================================ *)

procedure ScaffoldProject(const ProjName: string);
var
  SL : TStringList;
  Dir: string;
begin
  Dir := ProjName;
  if DirectoryExists(Dir) then
  begin
    PrintError('Directory already exists: ' + Dir);
    Halt(1);
  end;

  ForceDirectories(Dir);
  ForceDirectories(Dir + '/src');
  ForceDirectories(Dir + '/tests');
  ForceDirectories(Dir + '/bin');

  (* build.xprj *)
  SL := TStringList.Create;
  try
    SL.Add('# ' + ProjName + ' — build.xprj');
    SL.Add('# Generated by buildxprj ' + TOOL_VERSION);
    SL.Add('');
    SL.Add('project ' + ProjName + ' {');
    SL.Add('    version:     "0.1.0"');
    SL.Add('    description: "' + ProjName + ' Kayte project"');
    SL.Add('    author:      ""');
    SL.Add('    entry:       "src/main.kayte"');
    SL.Add('    interpreter: "kaytec"');
    SL.Add('    output:      "bin/' + LowerCase(ProjName) + '"');
    SL.Add('}');
    SL.Add('');
    SL.Add('# Project-level variables');
    SL.Add('set KAYTEC = "kaytec"');
    SL.Add('set SRC    = "src"');
    SL.Add('set TESTS  = "tests"');
    SL.Add('set BIN    = "bin"');
    SL.Add('');
    SL.Add('# ---- Targets -----------------------------------------------');
    SL.Add('');
    SL.Add('target build {');
    SL.Add('    description: "Check syntax and run the entry point"');
    SL.Add('    run: "${KAYTEC} ${SRC}/main.kayte"');
    SL.Add('}');
    SL.Add('');
    SL.Add('target run {');
    SL.Add('    description: "Run the application"');
    SL.Add('    depends: build');
    SL.Add('    run: "${KAYTEC} ${SRC}/main.kayte"');
    SL.Add('}');
    SL.Add('');
    SL.Add('target test {');
    SL.Add('    description: "Run test suite"');
    SL.Add('    run: "${KAYTEC} ${TESTS}/run_tests.kayte"');
    SL.Add('}');
    SL.Add('');
    SL.Add('target clean {');
    SL.Add('    description: "Remove build outputs"');
    SL.Add('    delete: "${BIN}/"');
    SL.Add('}');
    SL.Add('');
    SL.Add('target package {');
    SL.Add('    description: "Create distribution archive"');
    SL.Add('    depends: build');
    SL.Add('    shell: "tar czf ${NAME}-${VERSION}.tar.gz ${BIN}/ src/ LICENSE README.md"');
    SL.Add('}');
    SL.Add('');
    SL.Add('target install {');
    SL.Add('    description: "Install to /usr/local/bin"');
    SL.Add('    depends: build');
    SL.Add('    shell: "sudo cp ${BIN}/' + LowerCase(ProjName) + ' /usr/local/bin/${NAME}"');
    SL.Add('}');
    SL.SaveToFile(Dir + '/build.xprj');
  finally SL.Free; end;

  (* src/main.kayte *)
  SL := TStringList.Create;
  try
    SL.Add('// ' + ProjName + ' — main.kayte');
    SL.Add('// Entry point for the ' + ProjName + ' project');
    SL.Add('');
    SL.Add('print("Hello from ' + ProjName + '!")');
    SL.Add('');
    SL.Add('function greet(name) {');
    SL.Add('    print("Welcome, " + name + "!");');
    SL.Add('    return name;');
    SL.Add('}');
    SL.Add('');
    SL.Add('greet("World");');
    SL.SaveToFile(Dir + '/src/main.kayte');
  finally SL.Free; end;

  (* tests/run_tests.kayte *)
  SL := TStringList.Create;
  try
    SL.Add('// ' + ProjName + ' — run_tests.kayte');
    SL.Add('');
    SL.Add('var passed = 0;');
    SL.Add('var failed = 0;');
    SL.Add('');
    SL.Add('function assert(condition, message) {');
    SL.Add('    if condition {');
    SL.Add('        print("[PASS] " + message);');
    SL.Add('        passed++;');
    SL.Add('    } else {');
    SL.Add('        print("[FAIL] " + message);');
    SL.Add('        failed++;');
    SL.Add('    }');
    SL.Add('}');
    SL.Add('');
    SL.Add('// Add your tests here');
    SL.Add('assert(1 + 1 == 2, "basic arithmetic");');
    SL.Add('assert(len("hello") == 5, "string length");');
    SL.Add('');
    SL.Add('print("Results: " + passed + " passed, " + failed + " failed");');
    SL.SaveToFile(Dir + '/tests/run_tests.kayte');
  finally SL.Free; end;

  (* README.md *)
  SL := TStringList.Create;
  try
    SL.Add('# ' + ProjName);
    SL.Add('');
    SL.Add('A Kayte project.');
    SL.Add('');
    SL.Add('## Build');
    SL.Add('');
    SL.Add('```bash');
    SL.Add('buildxprj build');
    SL.Add('```');
    SL.Add('');
    SL.Add('## Run');
    SL.Add('');
    SL.Add('```bash');
    SL.Add('buildxprj run');
    SL.Add('```');
    SL.Add('');
    SL.Add('## Test');
    SL.Add('');
    SL.Add('```bash');
    SL.Add('buildxprj test');
    SL.Add('```');
    SL.SaveToFile(Dir + '/README.md');
  finally SL.Free; end;

  (* .gitignore *)
  SL := TStringList.Create;
  try
    SL.Add('bin/');
    SL.Add('build/');
    SL.Add('*.tar.gz');
    SL.Add('*.zip');
    SL.SaveToFile(Dir + '/.gitignore');
  finally SL.Free; end;

  PrintOK('Project scaffolded: ' + Dir + '/');
  WriteLn('');
  WriteLn('  cd ' + Dir);
  WriteLn('  buildxprj run');
end;

(* ============================================================
  List targets
  ============================================================ *)

procedure ListTargets(const Proj: TXProject);
var
  I    : Integer;
  T    : TXTarget;
  Desc : string;
begin
  WriteLn('');
  WriteLn(CLR_BOLD + Proj.Name + CLR_RESET + '  v' + Proj.Version);
  if Proj.Description <> '' then
    WriteLn(CLR_GRAY + Proj.Description + CLR_RESET);
  WriteLn('');
  WriteLn('Targets:');
  for I := 0 to Proj.TargetCount - 1 do
  begin
    T := Proj.Targets[I];
    Desc := T.Description;
    if Desc = '' then Desc := '(no description)';
    WriteLn('  ' + CLR_CYAN + PadRight(T.Name, 20) + CLR_RESET +
            CLR_GRAY + Desc + CLR_RESET);
  end;
  WriteLn('');
  WriteLn('Run:  buildxprj <target>');
  WriteLn('');
end;

(* ============================================================
  Help
  ============================================================ *)

procedure PrintHelp;
begin
  WriteLn('');
  WriteLn(CLR_BOLD + TOOL_NAME + ' ' + TOOL_VERSION + CLR_RESET +
          ' — Build tool for .kayte / .ctm projects');
  WriteLn('');
  WriteLn('Usage:');
  WriteLn('  ' + TOOL_NAME + '                         read build.xprj, run default target');
  WriteLn('  ' + TOOL_NAME + ' <target>                run a named target');
  WriteLn('  ' + TOOL_NAME + ' <file.xprj> <target>    explicit project file + target');
  WriteLn('  ' + TOOL_NAME + ' init <name>             scaffold a new project');
  WriteLn('  ' + TOOL_NAME + ' list                    list targets in build.xprj');
  WriteLn('  ' + TOOL_NAME + ' version                 print version');
  WriteLn('  ' + TOOL_NAME + ' help                    print this help');
  WriteLn('');
  WriteLn('Built-in targets (if defined in .xprj):');
  WriteLn('  build     compile / validate the project');
  WriteLn('  run       execute the entry point');
  WriteLn('  test      run tests');
  WriteLn('  clean     remove outputs');
  WriteLn('  package   create a release archive');
  WriteLn('  install   install to the system');
  WriteLn('');
  WriteLn('.xprj file format:');
  WriteLn('  project MyApp {');
  WriteLn('      version:     "1.0.0"');
  WriteLn('      entry:       "src/main.kayte"');
  WriteLn('      interpreter: "kaytec"');
  WriteLn('  }');
  WriteLn('');
  WriteLn('  set KAYTEC = "kaytec"');
  WriteLn('');
  WriteLn('  target build {');
  WriteLn('      description: "Run the project"');
  WriteLn('      run: "${KAYTEC} src/main.kayte"');
  WriteLn('  }');
  WriteLn('');
  WriteLn('  target clean {');
  WriteLn('      delete: "bin/"');
  WriteLn('  }');
  WriteLn('');
  WriteLn('  target package {');
  WriteLn('      depends: build');
  WriteLn('      shell: "tar czf app.tar.gz bin/ src/"');
  WriteLn('  }');
  WriteLn('');
end;

(* ============================================================
  Entry point
  ============================================================ *)

var
  Proj      : TXProject;
  XPrjFile  : string;
  TargetArg : string;
  ArgIdx    : Integer;

begin
  (* No args — show help *)
  if ParamCount = 0 then
  begin
    if FileExists(DEFAULT_FILE) then
    begin
      Proj := ParseProject(DEFAULT_FILE);
      ListTargets(Proj);
    end
    else
      PrintHelp;
    Halt(0);
  end;

  (* Single-word commands *)
  if ParamCount = 1 then
  begin
    if ParamStr(1) = 'version' then
    begin
      WriteLn(TOOL_NAME + ' ' + TOOL_VERSION);
      Halt(0);
    end;
    if ParamStr(1) = 'help' then
    begin
      PrintHelp;
      Halt(0);
    end;
  end;

  (* init <name> *)
  if (ParamCount >= 2) and (ParamStr(1) = 'init') then
  begin
    ScaffoldProject(ParamStr(2));
    Halt(0);
  end;
  if (ParamCount = 1) and (ParamStr(1) = 'init') then
  begin
    PrintError('Usage: buildxprj init <project-name>');
    Halt(1);
  end;

  (* Detect whether first arg is a .xprj file or a target name *)
  XPrjFile  := DEFAULT_FILE;
  TargetArg := '';
  ArgIdx    := 1;

  if ExtractFileExt(ParamStr(1)) = '.xprj' then
  begin
    XPrjFile := ParamStr(1);
    ArgIdx   := 2;
  end;

  if ArgIdx <= ParamCount then
    TargetArg := ParamStr(ArgIdx)
  else
    TargetArg := 'build';  (* default target *)

  Proj := ParseProject(XPrjFile);

  (* Expand variables in project fields now that VarCount is set *)
  Proj.Interpreter := ExpandVars(Proj.Interpreter, Proj);
  Proj.Entry       := ExpandVars(Proj.Entry,       Proj);
  Proj.Output      := ExpandVars(Proj.Output,      Proj);

  if TargetArg = 'list' then
  begin
    ListTargets(Proj);
    Halt(0);
  end;

  PrintInfo('Project: ' + CLR_BOLD + Proj.Name + CLR_RESET +
            '  v' + Proj.Version +
            '  [' + XPrjFile + ']');

  GExecCount := 0;
  RunTarget(Proj, TargetArg);
  WriteLn('');
end.

