unit WebRunner;

{ ============================================================
  WebRunner — subprocess wrapper for web tooling
  ------------------------------------------------------------
  Wraps npm / node / npx / sass / esbuild via TProcess.
  Used exclusively by WebPlugin; no CTM types here.
  ============================================================ }

{$mode objfpc}{$H+}

interface

uses SysUtils, Classes, Process;

type
  TWebResult = record
    Output  : string;
    ExitCode: Integer;
    OK      : Boolean;
  end;

  TWebRunner = class
  private
    FWorkDir: string;
    function Run(const Bin: string;
                 const Args: array of string): TWebResult;
  public
    constructor Create(const WorkDir: string = '');

    property WorkDir: string read FWorkDir write FWorkDir;

    { ---- Node / NPM ---- }
    function Node(const Script: string;
                  const ExtraArgs: array of string): TWebResult;
    function Npm(const Args: array of string): TWebResult;
    function Npx(const Args: array of string): TWebResult;
    function NpmInstall(const Packages: array of string;
                        DevDep: Boolean = False): TWebResult;
    function NpmUninstall(const Package_: string): TWebResult;
    function NpmRun(const Script: string): TWebResult;
    function NpmInit(const Name: string): TWebResult;

    { ---- Sass (Dart Sass CLI) ---- }
    function SassCompile(const Input, Output_: string;
                         Compressed: Boolean = False): TWebResult;
    function SassWatch(const Input, Output_: string): TWebResult;

    { ---- esbuild ---- }
    function Esbuild(const Entry, Output_: string;
                     Bundle, Minify: Boolean;
                     const Format: string = 'esm'): TWebResult;
    function EsbuildServe(const Outdir: string; Port: Integer): TWebResult;

    { ---- Simple static server (node built-in) ---- }
    function ServeStatic(const Dir: string; Port: Integer): TWebResult;

    { ---- Tool availability checks ---- }
    function HasNode: Boolean;
    function HasNpm: Boolean;
    function HasSass: Boolean;
    function HasEsbuild: Boolean;
    function NodeVersion: string;
    function NpmVersion: string;
  end;

implementation

constructor TWebRunner.Create(const WorkDir: string);
begin
  inherited Create;
  if WorkDir <> '' then FWorkDir := WorkDir
  else FWorkDir := GetCurrentDir;
end;

function TWebRunner.Run(const Bin: string;
                        const Args: array of string): TWebResult;
var
  P   : TProcess;
  Buf : array[0..8191] of Byte;
  N   : LongInt;
  Raw : string;
  I   : Integer;
begin
  Result.Output := ''; Result.ExitCode := -1; Result.OK := False;
  P := TProcess.Create(nil);
  try
    P.Executable       := Bin;
    P.CurrentDirectory := FWorkDir;
    P.Options          := [poUsePipes, poStderrToOutPut];
    for I := Low(Args) to High(Args) do
      P.Parameters.Add(Args[I]);
    try
      P.Execute;
      Raw := '';
      repeat
        N := P.Output.Read(Buf, SizeOf(Buf));
        if N > 0 then Raw := Raw + Copy(PChar(@Buf[0]), 1, N);
      until N = 0;
      P.WaitOnExit;
      Result.Output   := Trim(Raw);
      Result.ExitCode := P.ExitCode;
      Result.OK       := P.ExitCode = 0;
    except
      on E: Exception do
        Result.Output := Bin + ' not found: ' + E.Message;
    end;
  finally
    P.Free;
  end;
end;

{ ---- Node / NPM ---- }

function TWebRunner.Node(const Script: string;
                         const ExtraArgs: array of string): TWebResult;
var Args: TStringList;
    A: array of string;
    I: Integer;
begin
  SetLength(A, 1 + Length(ExtraArgs));
  A[0] := Script;
  for I := Low(ExtraArgs) to High(ExtraArgs) do
    A[I + 1] := ExtraArgs[I];
  Result := Run('node', A);
end;

function TWebRunner.Npm(const Args: array of string): TWebResult;
begin
  Result := Run('npm', Args);
end;

function TWebRunner.Npx(const Args: array of string): TWebResult;
begin
  Result := Run('npx', Args);
end;

function TWebRunner.NpmInstall(const Packages: array of string;
                               DevDep: Boolean): TWebResult;
var Args: array of string;
    I, Base: Integer;
begin
  if DevDep then
  begin
    SetLength(Args, 3 + Length(Packages));
    Args[0] := 'install';
    Args[1] := '--save-dev';
    Base := 2;
  end
  else
  begin
    SetLength(Args, 2 + Length(Packages));
    Args[0] := 'install';
    Base := 1;
  end;
  for I := Low(Packages) to High(Packages) do
    Args[Base + I] := Packages[I];
  Result := Run('npm', Args);
end;

function TWebRunner.NpmUninstall(const Package_: string): TWebResult;
begin
  Result := Run('npm', ['uninstall', Package_]);
end;

function TWebRunner.NpmRun(const Script: string): TWebResult;
begin
  Result := Run('npm', ['run', Script]);
end;

function TWebRunner.NpmInit(const Name: string): TWebResult;
begin
  Result := Run('npm', ['init', '-y', '--name', Name]);
end;

{ ---- Sass ---- }

function TWebRunner.SassCompile(const Input, Output_: string;
                                Compressed: Boolean): TWebResult;
begin
  if Compressed then
    Result := Run('sass', ['--style=compressed', '--no-source-map',
                            Input + ':' + Output_])
  else
    Result := Run('sass', ['--style=expanded', '--source-map',
                            Input + ':' + Output_]);
end;

function TWebRunner.SassWatch(const Input, Output_: string): TWebResult;
begin
  Result := Run('sass', ['--watch', Input + ':' + Output_]);
end;

{ ---- esbuild ---- }

function TWebRunner.Esbuild(const Entry, Output_: string;
                            Bundle, Minify: Boolean;
                            const Format: string): TWebResult;
var Args: TStringList;
    A: array of string;
    N: Integer;
begin
  N := 3;
  if Bundle then Inc(N);
  if Minify then Inc(N);
  SetLength(A, N);
  N := 0;
  A[N] := Entry; Inc(N);
  A[N] := '--outfile=' + Output_; Inc(N);
  A[N] := '--format=' + Format;  Inc(N);
  if Bundle then begin A[N] := '--bundle'; Inc(N); end;
  if Minify then begin A[N] := '--minify'; Inc(N); end;
  Result := Run('esbuild', A);
end;

function TWebRunner.EsbuildServe(const Outdir: string; Port: Integer): TWebResult;
begin
  Result := Run('esbuild', [
    '--serve=' + IntToStr(Port),
    '--servedir=' + Outdir
  ]);
end;

{ ---- Static server via Node built-in ---- }

function TWebRunner.ServeStatic(const Dir: string; Port: Integer): TWebResult;
const
  ServerScript =
    'import http from "http";' +
    'import fs from "fs";' +
    'import path from "path";' +
    'import { fileURLToPath } from "url";' +
    'const MIME={".html":"text/html",".css":"text/css",' +
    '".js":"application/javascript",".json":"application/json",' +
    '".png":"image/png",".jpg":"image/jpeg",".svg":"image/svg+xml"};' +
    'const root = process.argv[2] || ".";' +
    'const port = Number(process.argv[3]) || 3000;' +
    'http.createServer((req, res) => {' +
    '  let p = path.join(root, req.url === "/" ? "index.html" : req.url);' +
    '  if (!fs.existsSync(p)) p = path.join(root, "index.html");' +
    '  const ext = path.extname(p);' +
    '  res.writeHead(200, {"Content-Type": MIME[ext] || "text/plain"});' +
    '  fs.createReadStream(p).pipe(res);' +
    '}).listen(port, () => console.log(`Serving ${root}  http://localhost:${port}`));';
var
  TmpFile: string;
  F: TextFile;
begin
  { Write a tiny inline server script to /tmp }
  TmpFile := GetTempDir + 'ctm_serve.mjs';
  AssignFile(F, TmpFile);
  Rewrite(F);
  WriteLn(F, ServerScript);
  CloseFile(F);
  Result := Run('node', [TmpFile, Dir, IntToStr(Port)]);
end;

{ ---- Tool checks ---- }

function TWebRunner.HasNode: Boolean;
begin
  Result := Run('node', ['--version']).OK;
end;

function TWebRunner.HasNpm: Boolean;
begin
  Result := Run('npm', ['--version']).OK;
end;

function TWebRunner.HasSass: Boolean;
begin
  Result := Run('sass', ['--version']).OK;
end;

function TWebRunner.HasEsbuild: Boolean;
begin
  Result := Run('esbuild', ['--version']).OK;
end;

function TWebRunner.NodeVersion: string;
begin
  Result := Run('node', ['--version']).Output;
end;

function TWebRunner.NpmVersion: string;
begin
  Result := Run('npm', ['--version']).Output;
end;

end.
