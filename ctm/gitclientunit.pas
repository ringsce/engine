unit GitClientUnit;

{ ============================================================
  GitClientUnit — shared Git runner
  ------------------------------------------------------------
  Used by both:
    gitplugin.pas     — CTM DSL plugin  (git.* namespace)
    CTMEditorUnit.pas — editor overlays (F2 status, F3 diff …)

  All operations shell out to the system `git` binary via
  TProcess and return captured stdout+stderr as a string.
  The working directory is always the directory that contains
  the file being edited, or the process CWD if no file is open.
  ============================================================ }

{$mode objfpc}{$H+}

interface

uses SysUtils, Classes, Process;

type
  { Result of every git operation }
  TGitResult = record
    Output  : string;   { captured stdout + stderr }
    ExitCode: Integer;
    OK      : Boolean;  { ExitCode = 0 }
  end;

  TGitClient = class
  private
    FWorkDir: string;
    function  Run(const Args: array of string): TGitResult;
  public
    constructor Create(const WorkDir: string = '');

    { Working directory (set to file's directory before each op) }
    property WorkDir: string read FWorkDir write FWorkDir;

    { ---- Repository lifecycle ---- }
    function Init: TGitResult;
    function Clone(const URL, DestDir: string): TGitResult;

    { ---- Remote sync ---- }
    function Fetch(const Remote: string = 'origin'): TGitResult;
    function Pull(const Remote: string = 'origin';
                  const Branch: string = ''): TGitResult;
    function Push(const Remote: string = 'origin';
                  const Branch: string = '';
                  Force: Boolean = False): TGitResult;

    { ---- Staging ---- }
    function Add(const PathSpec: string = '.'): TGitResult;
    function AddAll: TGitResult;
    function Reset(const PathSpec: string = ''): TGitResult;
    function ResetHard(const Ref: string = 'HEAD'): TGitResult;

    { ---- Committing ---- }
    function Commit(const Message: string;
                    AllModified: Boolean = False): TGitResult;
    function AmendCommit(const Message: string = ''): TGitResult;

    { ---- Inspection ---- }
    function Status(Short: Boolean = True): TGitResult;
    function Diff(const PathSpec: string = '';
                  Cached: Boolean = False): TGitResult;
    function Log(Lines: Integer = 10;
                 const Format: string = '--oneline'): TGitResult;
    function Show(const Ref: string = 'HEAD'): TGitResult;
    function Blame(const FileName: string;
                   FromLine, ToLine: Integer): TGitResult;

    { ---- Branching ---- }
    function CurrentBranch: string;           { '' if not a repo }
    function ListBranches(Remote: Boolean = False): TGitResult;
    function Checkout(const Branch: string;
                      CreateNew: Boolean = False): TGitResult;
    function Merge(const Branch: string): TGitResult;
    function Rebase(const Branch: string): TGitResult;

    { ---- Tags ---- }
    function Tag(const Name: string;
                 const Message: string = ''): TGitResult;
    function ListTags: TGitResult;

    { ---- Stash ---- }
    function StashPush(const Message: string = ''): TGitResult;
    function StashPop: TGitResult;
    function StashList: TGitResult;

    { ---- Remotes ---- }
    function ListRemotes: TGitResult;
    function AddRemote(const Name, URL: string): TGitResult;
    function RemoveRemote(const Name: string): TGitResult;

    { ---- Utility ---- }
    function IsRepo: Boolean;
    function RootDir: string;       { top-level repo directory }
  end;

{ Convenience function: detect branch from any path }
function GitBranchAt(const Path: string): string;

implementation

{ ============================================================
  TGitClient
  ============================================================ }

constructor TGitClient.Create(const WorkDir: string);
begin
  inherited Create;
  if WorkDir <> '' then
    FWorkDir := WorkDir
  else
    FWorkDir := GetCurrentDir;
end;

function TGitClient.Run(const Args: array of string): TGitResult;
var
  P   : TProcess;
  SL  : TStringList;
  Buf : array[0..4095] of Byte;
  N   : LongInt;
  Raw : string;
  I   : Integer;
begin
  Result.Output   := '';
  Result.ExitCode := -1;
  Result.OK       := False;

  P  := TProcess.Create(nil);
  SL := TStringList.Create;
  try
    P.Executable      := 'git';
    P.CurrentDirectory := FWorkDir;
    P.Options         := [poUsePipes, poStderrToOutPut];

    for I := Low(Args) to High(Args) do
      P.Parameters.Add(Args[I]);

    try
      P.Execute;
      Raw := '';
      repeat
        N := P.Output.Read(Buf, SizeOf(Buf));
        if N > 0 then
          Raw := Raw + Copy(PChar(@Buf[0]), 1, N);
      until N = 0;
      P.WaitOnExit;

      Result.Output   := Trim(Raw);
      Result.ExitCode := P.ExitCode;
      Result.OK       := P.ExitCode = 0;
    except
      on E: Exception do
        Result.Output := 'git not found: ' + E.Message;
    end;
  finally
    SL.Free;
    P.Free;
  end;
end;

{ ---- Repository lifecycle ---- }

function TGitClient.Init: TGitResult;
begin Result := Run(['init']); end;

function TGitClient.Clone(const URL, DestDir: string): TGitResult;
begin
  if DestDir <> '' then
    Result := Run(['clone', URL, DestDir])
  else
    Result := Run(['clone', URL]);
end;

{ ---- Remote sync ---- }

function TGitClient.Fetch(const Remote: string): TGitResult;
begin Result := Run(['fetch', Remote]); end;

function TGitClient.Pull(const Remote, Branch: string): TGitResult;
begin
  if Branch <> '' then
    Result := Run(['pull', Remote, Branch])
  else
    Result := Run(['pull', '--rebase', Remote]);
end;

function TGitClient.Push(const Remote, Branch: string; Force: Boolean): TGitResult;
var Args: array of string;
begin
  if Force then
  begin
    if Branch <> '' then
      Result := Run(['push', '--force', Remote, Branch])
    else
      Result := Run(['push', '--force', Remote]);
  end
  else
  begin
    if Branch <> '' then
      Result := Run(['push', Remote, Branch])
    else
      Result := Run(['push', Remote]);
  end;
end;

{ ---- Staging ---- }

function TGitClient.Add(const PathSpec: string): TGitResult;
begin Result := Run(['add', PathSpec]); end;

function TGitClient.AddAll: TGitResult;
begin Result := Run(['add', '-A']); end;

function TGitClient.Reset(const PathSpec: string): TGitResult;
begin
  if PathSpec <> '' then
    Result := Run(['reset', 'HEAD', PathSpec])
  else
    Result := Run(['reset', 'HEAD']);
end;

function TGitClient.ResetHard(const Ref: string): TGitResult;
begin Result := Run(['reset', '--hard', Ref]); end;

{ ---- Committing ---- }

function TGitClient.Commit(const Message: string; AllModified: Boolean): TGitResult;
begin
  if AllModified then
    Result := Run(['commit', '-am', Message])
  else
    Result := Run(['commit', '-m', Message]);
end;

function TGitClient.AmendCommit(const Message: string): TGitResult;
begin
  if Message <> '' then
    Result := Run(['commit', '--amend', '-m', Message])
  else
    Result := Run(['commit', '--amend', '--no-edit']);
end;

{ ---- Inspection ---- }

function TGitClient.Status(Short: Boolean): TGitResult;
begin
  if Short then
    Result := Run(['status', '--short', '--branch'])
  else
    Result := Run(['status']);
end;

function TGitClient.Diff(const PathSpec: string; Cached: Boolean): TGitResult;
begin
  if Cached then
  begin
    if PathSpec <> '' then Result := Run(['diff', '--cached', PathSpec])
    else                    Result := Run(['diff', '--cached']);
  end
  else
  begin
    if PathSpec <> '' then Result := Run(['diff', PathSpec])
    else                    Result := Run(['diff']);
  end;
end;

function TGitClient.Log(Lines: Integer; const Format: string): TGitResult;
begin
  Result := Run(['log', '-' + IntToStr(Lines),
                 Format,
                 '--decorate',
                 '--graph']);
end;

function TGitClient.Show(const Ref: string): TGitResult;
begin Result := Run(['show', '--stat', Ref]); end;

function TGitClient.Blame(const FileName: string;
                          FromLine, ToLine: Integer): TGitResult;
begin
  if (FromLine > 0) and (ToLine >= FromLine) then
    Result := Run(['blame', '-L',
                   IntToStr(FromLine) + ',' + IntToStr(ToLine),
                   FileName])
  else
    Result := Run(['blame', FileName]);
end;

{ ---- Branching ---- }

function TGitClient.CurrentBranch: string;
var R: TGitResult;
begin
  R := Run(['rev-parse', '--abbrev-ref', 'HEAD']);
  if R.OK then Result := Trim(R.Output)
  else         Result := '';
end;

function TGitClient.ListBranches(Remote: Boolean): TGitResult;
begin
  if Remote then
    Result := Run(['branch', '-r'])
  else
    Result := Run(['branch', '-v']);
end;

function TGitClient.Checkout(const Branch: string; CreateNew: Boolean): TGitResult;
begin
  if CreateNew then
    Result := Run(['checkout', '-b', Branch])
  else
    Result := Run(['checkout', Branch]);
end;

function TGitClient.Merge(const Branch: string): TGitResult;
begin Result := Run(['merge', Branch]); end;

function TGitClient.Rebase(const Branch: string): TGitResult;
begin Result := Run(['rebase', Branch]); end;

{ ---- Tags ---- }

function TGitClient.Tag(const Name, Message: string): TGitResult;
begin
  if Message <> '' then
    Result := Run(['tag', '-a', Name, '-m', Message])
  else
    Result := Run(['tag', Name]);
end;

function TGitClient.ListTags: TGitResult;
begin Result := Run(['tag', '-l', '--sort=-version:refname']); end;

{ ---- Stash ---- }

function TGitClient.StashPush(const Message: string): TGitResult;
begin
  if Message <> '' then
    Result := Run(['stash', 'push', '-m', Message])
  else
    Result := Run(['stash', 'push']);
end;

function TGitClient.StashPop: TGitResult;
begin Result := Run(['stash', 'pop']); end;

function TGitClient.StashList: TGitResult;
begin Result := Run(['stash', 'list']); end;

{ ---- Remotes ---- }

function TGitClient.ListRemotes: TGitResult;
begin Result := Run(['remote', '-v']); end;

function TGitClient.AddRemote(const Name, URL: string): TGitResult;
begin Result := Run(['remote', 'add', Name, URL]); end;

function TGitClient.RemoveRemote(const Name: string): TGitResult;
begin Result := Run(['remote', 'remove', Name]); end;

{ ---- Utility ---- }

function TGitClient.IsRepo: Boolean;
var R: TGitResult;
begin
  R := Run(['rev-parse', '--is-inside-work-tree']);
  Result := R.OK and (Trim(R.Output) = 'true');
end;

function TGitClient.RootDir: string;
var R: TGitResult;
begin
  R := Run(['rev-parse', '--show-toplevel']);
  if R.OK then Result := Trim(R.Output) else Result := '';
end;

{ ============================================================
  Standalone helper
  ============================================================ }

function GitBranchAt(const Path: string): string;
var G: TGitClient;
begin
  G := TGitClient.Create(Path);
  try
    Result := G.CurrentBranch;
  finally
    G.Free;
  end;
end;

end.
