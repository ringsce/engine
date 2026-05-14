unit FilePlugin;

{ ============================================================
  CTM File DSL Plugin
  ------------------------------------------------------------
  Namespace : file
  Keywords  : read   write  append  exists
              delete copy   lines   mkdir

  Example CTM script
  ------------------
    file.write "hello.txt" "Hello, World!"
    file.append "hello.txt" " More text."
    file.exists "hello.txt" ok        # ok = 1 (true) or 0 (false)
    file.read   "hello.txt" content
    print content
    file.lines  "hello.txt" n         # n = number of lines
    file.copy   "hello.txt" "backup.txt"
    file.delete "hello.txt"
  ============================================================ }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, CTMPluginAPI, PluginManager;

type
  TFilePlugin = class(TCTMPlugin)
  public
    function  Name: string; override;
    function  Namespace: string; override;
    function  Keywords: TStringArray; override;
    procedure Execute(const Keyword: string;
                      Context: ICTMContext); override;
  end;

implementation

function TFilePlugin.Name: string;
begin
  Result := 'File I/O DSL Plugin';
end;

function TFilePlugin.Namespace: string;
begin
  Result := 'file';
end;

function TFilePlugin.Keywords: TStringArray;
begin
  Result := TStringArray.Create(
    'read', 'write', 'append', 'exists',
    'delete', 'copy', 'lines', 'mkdir'
  );
end;

procedure TFilePlugin.Execute(const Keyword: string; Context: ICTMContext);
var
  Path, Path2, Text: string;
  SL  : TStringList;
  F   : TextFile;
  A, B: TCTMValue;
  R   : TCTMValue;
  Dest: string;

  procedure Store(const V: TCTMValue);
  begin
    if Context.Current.Kind = tkIdentifier then
    begin
      Dest := Context.Current.Value;
      Context.Advance;
      Context.SetVar(Dest, V);
    end
    else
      Context.Print(CTMValueToStr(V));
  end;

begin
  if Keyword = 'read' then
  begin
    { file.read <path> [dest] — read entire file into variable or print }
    A    := Context.EvalExpr;
    Path := A.SVal;
    if not FileExists(Path) then
      raise Exception.Create('[file.read] File not found: ' + Path);
    SL := TStringList.Create;
    try
      SL.LoadFromFile(Path);
      R := CTMStr(SL.Text);
    finally
      SL.Free;
    end;
    Store(R);
  end

  else if Keyword = 'write' then
  begin
    { file.write <path> <content> — overwrite file }
    A    := Context.EvalExpr;
    B    := Context.EvalExpr;
    Path := A.SVal;
    Text := B.SVal;
    AssignFile(F, Path);
    Rewrite(F);
    try
      WriteLn(F, Text);
    finally
      CloseFile(F);
    end;
    Context.Print('[file.write] Written: ' + Path);
  end

  else if Keyword = 'append' then
  begin
    { file.append <path> <content> }
    A    := Context.EvalExpr;
    B    := Context.EvalExpr;
    Path := A.SVal;
    Text := B.SVal;
    AssignFile(F, Path);
    if FileExists(Path) then
      Append(F)
    else
      Rewrite(F);
    try
      WriteLn(F, Text);
    finally
      CloseFile(F);
    end;
    Context.Print('[file.append] Appended to: ' + Path);
  end

  else if Keyword = 'exists' then
  begin
    { file.exists <path> [dest] — sets dest to 1/0 }
    A    := Context.EvalExpr;
    Path := A.SVal;
    if FileExists(Path) then
      R := CTMInt(1)
    else
      R := CTMInt(0);
    Store(R);
  end

  else if Keyword = 'delete' then
  begin
    { file.delete <path> }
    A    := Context.EvalExpr;
    Path := A.SVal;
    if FileExists(Path) then
    begin
      DeleteFile(Path);
      Context.Print('[file.delete] Deleted: ' + Path);
    end
    else
      Context.Print('[file.delete] File not found: ' + Path);
  end

  else if Keyword = 'copy' then
  begin
    { file.copy <src> <dst> }
    A     := Context.EvalExpr;
    B     := Context.EvalExpr;
    Path  := A.SVal;
    Path2 := B.SVal;
    if not FileExists(Path) then
      raise Exception.Create('[file.copy] Source not found: ' + Path);
    SL := TStringList.Create;
    try
      SL.LoadFromFile(Path);
      SL.SaveToFile(Path2);
    finally
      SL.Free;
    end;
    Context.Print('[file.copy] ' + Path + ' → ' + Path2);
  end

  else if Keyword = 'lines' then
  begin
    { file.lines <path> [dest] — count of lines }
    A    := Context.EvalExpr;
    Path := A.SVal;
    if not FileExists(Path) then
      raise Exception.Create('[file.lines] File not found: ' + Path);
    SL := TStringList.Create;
    try
      SL.LoadFromFile(Path);
      R := CTMInt(SL.Count);
    finally
      SL.Free;
    end;
    Store(R);
  end

  else if Keyword = 'mkdir' then
  begin
    { file.mkdir <path> }
    A    := Context.EvalExpr;
    Path := A.SVal;
    if not DirectoryExists(Path) then
    begin
      if not ForceDirectories(Path) then
        raise Exception.Create('[file.mkdir] Cannot create: ' + Path);
    end;
    Context.Print('[file.mkdir] Directory ready: ' + Path);
  end;
end;

initialization
  PluginMgr.Register(TFilePlugin.Create);

end.
