unit GitPlugin;

{ ============================================================
  CTM Git DSL Plugin
  ------------------------------------------------------------
  Namespace : git
  Keywords  : init      clone     fetch     pull      push
              add       addall    reset     resethard
              commit    amend
              status    diff      log       show      blame
              branch    checkout  merge     rebase
              tag       tags
              stash     stashpop  stashlist
              remote    addremote rmremote
              isrepo    root

  Example CTM script
  ------------------
    # Show current branch + short status
    git.status result
    print result

    # Stage everything and commit
    git.addall
    git.commit "Fix: update plugin loader"

    # Push to origin
    git.push

    # Clone a repo
    git.clone "https://codeberg.org/ringsce/plugins.git" "plugins"

    # Create and switch branch
    git.checkout "feature/my-dsl" 1       # 1 = create new branch

    # Log last 5 commits
    git.log 5 logtext
    print logtext

    # Stash, rebase, restore
    git.stash "WIP before rebase"
    git.rebase "main"
    git.stashpop

    # Read branch name into a CTM variable
    git.branch branchName
    print branchName
  ============================================================ }

{$mode objfpc}{$H+}

interface

uses CTMPluginAPI, PluginManager, GitClientUnit;

type
  TGitPlugin = class(TCTMPlugin)
  private
    function MakeClient(Context: ICTMContext): TGitClient;
  public
    function  Name: string; override;
    function  Namespace: string; override;
    function  Keywords: TStringArray; override;
    procedure Execute(const Keyword: string; Context: ICTMContext); override;
  end;

implementation

uses SysUtils;

{ ============================================================
  Plugin metadata
  ============================================================ }

function TGitPlugin.Name: string;
begin
  Result := 'Git DSL Plugin';
end;

function TGitPlugin.Namespace: string;
begin
  Result := 'git';
end;

function TGitPlugin.Keywords: TStringArray;
begin
  Result := TStringArray.Create(
    'init',      'clone',     'fetch',     'pull',      'push',
    'add',       'addall',    'reset',     'resethard',
    'commit',    'amend',
    'status',    'diff',      'log',       'show',      'blame',
    'branch',    'checkout',  'merge',     'rebase',
    'tag',       'tags',
    'stash',     'stashpop',  'stashlist',
    'remote',    'addremote', 'rmremote',
    'isrepo',    'root'
  );
end;

{ Create a TGitClient whose working dir is the process CWD.
  Scripts can override with  git.cd "/my/path"  if added later. }
function TGitPlugin.MakeClient(Context: ICTMContext): TGitClient;
begin
  Result := TGitClient.Create; { uses GetCurrentDir }
end;

{ ============================================================
  Shared output helper
  ============================================================ }

procedure StoreOrPrint(const R: TGitResult; Context: ICTMContext;
                       const SuccessMsg: string = '');
var Dest: string;
begin
  { If next token is an identifier, store there }
  if Context.Current.Kind = tkIdentifier then
  begin
    Dest := Context.Current.Value;
    Context.Advance;
    if R.OK then
      Context.SetVar(Dest, CTMStr(R.Output))
    else
      Context.SetVar(Dest, CTMStr('ERROR: ' + R.Output));
  end
  else
  begin
    { Otherwise print to stdout }
    if R.Output <> '' then
      Context.Print(R.Output)
    else if R.OK and (SuccessMsg <> '') then
      Context.Print('[git] ' + SuccessMsg);

    if not R.OK then
      Context.Print('[git] Exit code: ' + IntToStr(R.ExitCode));
  end;
end;

{ ============================================================
  Execute dispatch
  ============================================================ }

procedure TGitPlugin.Execute(const Keyword: string; Context: ICTMContext);
var
  G              : TGitClient;
  R              : TGitResult;
  A, B, C, D    : TCTMValue;
  Dest, S1, S2  : string;
  N              : Integer;
  BoolVal        : Boolean;

  function RS: string; { read next string/identifier arg }
  begin
    A := Context.EvalExpr;
    Result := A.SVal;
  end;

  function RI: Integer; { read next integer arg }
  begin
    A := Context.EvalExpr;
    Result := A.IVal;
  end;

begin
  G := MakeClient(Context);
  try
    R.OK := False; R.Output := ''; R.ExitCode := 0;

    { ---- Repository lifecycle ---- }

    if Keyword = 'init' then
      R := G.Init

    else if Keyword = 'clone' then
    begin
      S1 := RS;   { URL }
      if Context.Current.Kind in [tkIdentifier, tkString] then
        S2 := RS  { optional destination dir }
      else
        S2 := '';
      R := G.Clone(S1, S2);
    end

    { ---- Remote sync ---- }

    else if Keyword = 'fetch' then
    begin
      if Context.Current.Kind in [tkIdentifier, tkString] then
        S1 := RS
      else
        S1 := 'origin';
      R := G.Fetch(S1);
    end

    else if Keyword = 'pull' then
    begin
      S1 := 'origin'; S2 := '';
      if Context.Current.Kind in [tkIdentifier, tkString] then S1 := RS;
      if Context.Current.Kind in [tkIdentifier, tkString] then S2 := RS;
      R := G.Pull(S1, S2);
    end

    else if Keyword = 'push' then
    begin
      S1 := 'origin'; S2 := ''; BoolVal := False;
      if Context.Current.Kind in [tkIdentifier, tkString] then S1 := RS;
      if Context.Current.Kind in [tkIdentifier, tkString] then S2 := RS;
      if Context.Current.Kind = tkNumber then
        BoolVal := Context.EvalExpr.IVal <> 0;
      R := G.Push(S1, S2, BoolVal);
    end

    { ---- Staging ---- }

    else if Keyword = 'add' then
    begin
      if Context.Current.Kind in [tkIdentifier, tkString, tkNumber] then
        S1 := RS
      else
        S1 := '.';
      R := G.Add(S1);
    end

    else if Keyword = 'addall' then
      R := G.AddAll

    else if Keyword = 'reset' then
    begin
      if Context.Current.Kind in [tkIdentifier, tkString] then
        S1 := RS
      else
        S1 := '';
      R := G.Reset(S1);
    end

    else if Keyword = 'resethard' then
    begin
      if Context.Current.Kind in [tkIdentifier, tkString] then
        S1 := RS
      else
        S1 := 'HEAD';
      R := G.ResetHard(S1);
    end

    { ---- Committing ---- }

    else if Keyword = 'commit' then
    begin
      S1 := RS;    { commit message }
      BoolVal := False;
      if Context.Current.Kind = tkNumber then
        BoolVal := Context.EvalExpr.IVal <> 0; { 1 = -a (all modified) }
      R := G.Commit(S1, BoolVal);
    end

    else if Keyword = 'amend' then
    begin
      if Context.Current.Kind = tkString then
        S1 := RS
      else
        S1 := '';
      R := G.AmendCommit(S1);
    end

    { ---- Inspection ---- }

    else if Keyword = 'status' then
    begin
      BoolVal := True;  { short by default }
      if Context.Current.Kind = tkNumber then
        BoolVal := Context.EvalExpr.IVal <> 0;
      R := G.Status(BoolVal);
      StoreOrPrint(R, Context, 'Status OK');
      G.Free;
      Exit;
    end

    else if Keyword = 'diff' then
    begin
      S1 := ''; BoolVal := False;
      if Context.Current.Kind = tkString then S1 := RS;
      if Context.Current.Kind = tkNumber then
        BoolVal := Context.EvalExpr.IVal <> 0; { 1 = --cached }
      R := G.Diff(S1, BoolVal);
      StoreOrPrint(R, Context, 'No diff.');
      G.Free;
      Exit;
    end

    else if Keyword = 'log' then
    begin
      N := 10;
      if Context.Current.Kind = tkNumber then
        N := RI;
      R := G.Log(N, '--oneline');
      StoreOrPrint(R, Context, 'No commits yet.');
      G.Free;
      Exit;
    end

    else if Keyword = 'show' then
    begin
      if Context.Current.Kind in [tkIdentifier, tkString] then
        S1 := RS
      else
        S1 := 'HEAD';
      R := G.Show(S1);
      StoreOrPrint(R, Context, '');
      G.Free;
      Exit;
    end

    else if Keyword = 'blame' then
    begin
      S1 := RS;   { filename }
      N  := 0;
      var ToLine := 0;
      if Context.Current.Kind = tkNumber then N := RI;
      if Context.Current.Kind = tkNumber then ToLine := RI;
      R := G.Blame(S1, N, ToLine);
      StoreOrPrint(R, Context, '');
      G.Free;
      Exit;
    end

    { ---- Branching ---- }

    else if Keyword = 'branch' then
    begin
      { git.branch [dest]  — store/print current branch name }
      S1 := G.CurrentBranch;
      R.OK := S1 <> '';
      R.Output := S1;
      R.ExitCode := 0;
      StoreOrPrint(R, Context, '');
      G.Free;
      Exit;
    end

    else if Keyword = 'checkout' then
    begin
      S1 := RS;   { branch name }
      BoolVal := False;
      if Context.Current.Kind = tkNumber then
        BoolVal := Context.EvalExpr.IVal <> 0;  { 1 = create new }
      R := G.Checkout(S1, BoolVal);
    end

    else if Keyword = 'merge' then
    begin
      S1 := RS;
      R := G.Merge(S1);
    end

    else if Keyword = 'rebase' then
    begin
      S1 := RS;
      R := G.Rebase(S1);
    end

    { ---- Tags ---- }

    else if Keyword = 'tag' then
    begin
      S1 := RS;   { tag name }
      if Context.Current.Kind = tkString then S2 := RS else S2 := '';
      R := G.Tag(S1, S2);
    end

    else if Keyword = 'tags' then
    begin
      R := G.ListTags;
      StoreOrPrint(R, Context, 'No tags.');
      G.Free;
      Exit;
    end

    { ---- Stash ---- }

    else if Keyword = 'stash' then
    begin
      if Context.Current.Kind = tkString then S1 := RS else S1 := '';
      R := G.StashPush(S1);
    end

    else if Keyword = 'stashpop' then
      R := G.StashPop

    else if Keyword = 'stashlist' then
    begin
      R := G.StashList;
      StoreOrPrint(R, Context, 'Stash is empty.');
      G.Free;
      Exit;
    end

    { ---- Remotes ---- }

    else if Keyword = 'remote' then
    begin
      R := G.ListRemotes;
      StoreOrPrint(R, Context, 'No remotes.');
      G.Free;
      Exit;
    end

    else if Keyword = 'addremote' then
    begin
      S1 := RS; S2 := RS;
      R := G.AddRemote(S1, S2);
    end

    else if Keyword = 'rmremote' then
    begin
      S1 := RS;
      R := G.RemoveRemote(S1);
    end

    { ---- Utility ---- }

    else if Keyword = 'isrepo' then
    begin
      BoolVal := G.IsRepo;
      if Context.Current.Kind = tkIdentifier then
      begin
        Dest := Context.Current.Value;
        Context.Advance;
        if BoolVal then Context.SetVar(Dest, CTMInt(1))
        else             Context.SetVar(Dest, CTMInt(0));
      end
      else
        Context.Print(IfThen(BoolVal, '1', '0'));
      G.Free;
      Exit;
    end

    else if Keyword = 'root' then
    begin
      S1 := G.RootDir;
      if Context.Current.Kind = tkIdentifier then
      begin
        Dest := Context.Current.Value;
        Context.Advance;
        Context.SetVar(Dest, CTMStr(S1));
      end
      else
        Context.Print(S1);
      G.Free;
      Exit;
    end;

    { ---- Default output handling ---- }
    StoreOrPrint(R, Context, Keyword + ' OK');

  finally
    G.Free;
  end;
end;

initialization
  PluginMgr.Register(TGitPlugin.Create);

end.
