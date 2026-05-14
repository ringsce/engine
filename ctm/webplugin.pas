unit WebPlugin;

{ ============================================================
  CTM Web DSL Plugin
  ------------------------------------------------------------
  Namespace : web
  Keywords  :
    Project setup
      init        scaffold     check
    HTML / CSS / JS authoring
      page        spa          html         css
      scss        js           json         component
      reactcomp   vuecomp      webcomp      route
    Build tooling configs
      viteconf     webpackconf  esbuildconf  tsconfig
      tailwindconf postcssconf  gitignore    readme
    Package management (npm / npx)
      install      uninstall    run          build
      dev          start        test         lint
      npx          exec
    Compilation / bundling
      compilescss  bundle       minify       serve
    Inspection
      version      env

  Example CTM scripts
  -------------------
    # Scaffold a fresh React project
    web.check                             # verify node/npm installed
    web.scaffold "react" "my-dashboard"
    web.install                           # npm install
    web.dev                               # npm run dev

    # Vanilla JS project from scratch
    web.init "hello" "Hello World" "Pedro" "0.1.0"
    web.page "public/index.html" "Hello" "src/app.js" "public/style.css"
    web.css  "public/style.css" "Hello"
    web.js   "src/app.js" "hello"
    web.esbuildconf "src/app.js" "public/bundle.js" "esm"
    web.bundle "src/app.js" "public/bundle.js"
    web.serve 8080

    # Express.js API server
    web.scaffold "express" "my-api"
    web.install
    web.route "users"
    web.dev

    # Compile SCSS
    web.scss "src/style.scss" "MyApp"
    web.compilescss "src/style.scss" "public/style.css"

    # Add a Vue component
    web.vuecomp "UserCard"

    # Check tool versions
    web.version versions
    print versions
  ============================================================ }

{$mode objfpc}{$H+}

interface

uses SysUtils, CTMPluginAPI, PluginManager, WebRunner, WebTemplates;

type
  TWebPlugin = class(TCTMPlugin)
  private
    FRunner: TWebRunner;

    { Write a UTF-8 file, creating parent dirs as needed }
    procedure WriteFile(const Path_, Content: string);

    { Ensure a directory exists }
    procedure EnsureDir(const Dir: string);

    { Read next string arg from context }
    function RS(Context: ICTMContext): string;

    { Read next integer arg }
    function RI(Context: ICTMContext; Default_: Integer = 0): Integer;

    { Output result to variable or stdout }
    procedure Store(const R: TWebResult; Context: ICTMContext;
                    const OkMsg: string = '');

    { Scaffold helpers }
    procedure ScaffoldVanilla(const ProjName: string);
    procedure ScaffoldReact(const ProjName: string);
    procedure ScaffoldVue(const ProjName: string);
    procedure ScaffoldExpress(const ProjName, Port: string);
    procedure ScaffoldHtmx(const ProjName: string);
    procedure ScaffoldAlpine(const ProjName: string);

  public
    constructor Create;
    destructor  Destroy; override;

    function  Name: string; override;
    function  Namespace: string; override;
    function  Keywords: TStringArray; override;
    procedure Execute(const Keyword: string; Context: ICTMContext); override;
    procedure Initialize; override;
  end;

implementation

uses Classes;

{ ============================================================
  Constructor / destructor
  ============================================================ }

constructor TWebPlugin.Create;
begin
  inherited Create;
  FRunner := TWebRunner.Create;
end;

destructor TWebPlugin.Destroy;
begin
  FRunner.Free;
  inherited Destroy;
end;

{ ============================================================
  Plugin metadata
  ============================================================ }

function TWebPlugin.Name: string;
begin
  Result := 'Web DSL Plugin (HTML + CSS + SCSS + JS/Node)';
end;

function TWebPlugin.Namespace: string;
begin
  Result := 'web';
end;

function TWebPlugin.Keywords: TStringArray;
begin
  Result := TStringArray.Create(
    { Project }
    'init',        'scaffold',     'check',
    { Authoring }
    'page',        'spa',          'html',        'css',
    'scss',        'js',           'json',        'component',
    'reactcomp',   'vuecomp',      'webcomp',     'route',
    { Tooling configs }
    'viteconf',    'webpackconf',  'esbuildconf', 'tsconfig',
    'tailwindconf','postcssconf',  'gitignore',   'readme',
    { npm }
    'install',     'uninstall',    'run',         'build',
    'dev',         'start',        'test',        'lint',
    'npx',         'exec',
    { Compile / bundle }
    'compilescss', 'bundle',       'minify',      'serve',
    { Info }
    'version',     'env'
  );
end;

procedure TWebPlugin.Initialize;
begin
  FRunner.WorkDir := GetCurrentDir;
end;

{ ============================================================
  Helpers
  ============================================================ }

procedure TWebPlugin.EnsureDir(const Dir: string);
begin
  if Dir <> '' then
    ForceDirectories(Dir);
end;

procedure TWebPlugin.WriteFile(const Path_, Content: string);
var
  SL : TStringList;
  Dir: string;
begin
  Dir := ExtractFileDir(Path_);
  if Dir <> '' then ForceDirectories(Dir);
  SL := TStringList.Create;
  try
    SL.Text := Content;
    SL.SaveToFile(Path_);
  finally
    SL.Free;
  end;
end;

function TWebPlugin.RS(Context: ICTMContext): string;
var V: TCTMValue;
begin
  V := Context.EvalExpr;
  Result := V.SVal;
end;

function TWebPlugin.RI(Context: ICTMContext; Default_: Integer): Integer;
begin
  if Context.Current.Kind = tkNumber then
    Result := Context.EvalExpr.IVal
  else
    Result := Default_;
end;

procedure TWebPlugin.Store(const R: TWebResult; Context: ICTMContext;
                           const OkMsg: string);
var Dest: string;
begin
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
    if R.Output <> '' then Context.Print(R.Output)
    else if R.OK and (OkMsg <> '') then Context.Print('[web] ' + OkMsg);
    if not R.OK then
      Context.Print('[web] failed (exit ' + IntToStr(R.ExitCode) + ')');
  end;
end;

{ ============================================================
  Scaffold helpers
  ============================================================ }

procedure TWebPlugin.ScaffoldVanilla(const ProjName: string);
begin
  EnsureDir(ProjName + '/src');
  EnsureDir(ProjName + '/public');
  EnsureDir(ProjName + '/dist');
  WriteFile(ProjName + '/package.json',
    TplPackageJson(ProjName, ProjName + ' web app', '', '0.1.0'));
  WriteFile(ProjName + '/public/index.html',
    TplHtmlSPA(ProjName, 'src/app.js', 'public/style.css'));
  WriteFile(ProjName + '/public/reset.css', TplCssReset);
  WriteFile(ProjName + '/public/style.css', TplCssMain(ProjName));
  WriteFile(ProjName + '/src/app.js', TplJsModule(ProjName));
  WriteFile(ProjName + '/build.js',
    TplEsbuildScript('src/app.js', 'dist/bundle.js', 'esm'));
  WriteFile(ProjName + '/.gitignore', TplGitignoreWeb);
  WriteFile(ProjName + '/README.md', TplReadme(ProjName, ProjName + ' web application'));
end;

procedure TWebPlugin.ScaffoldReact(const ProjName: string);
begin
  EnsureDir(ProjName + '/src');
  EnsureDir(ProjName + '/src/components');
  EnsureDir(ProjName + '/public');
  WriteFile(ProjName + '/package.json', TplPackageJsonReact(ProjName, ''));
  WriteFile(ProjName + '/index.html', TplHtmlSPA(ProjName, '/src/main.jsx', ''));
  WriteFile(ProjName + '/vite.config.js', TplViteConfig('react'));
  WriteFile(ProjName + '/tsconfig.json', TplTsConfig);
  WriteFile(ProjName + '/src/App.jsx', TplJsReactApp(ProjName));
  WriteFile(ProjName + '/src/main.jsx',
    'import { createRoot } from "react-dom/client";' + LineEnding +
    'import App from "./App.jsx";' + LineEnding +
    'import "./index.css";' + LineEnding +
    'createRoot(document.getElementById("root")).render(<App />);' + LineEnding);
  WriteFile(ProjName + '/src/index.css', TplCssReset);
  WriteFile(ProjName + '/.gitignore', TplGitignoreWeb);
  WriteFile(ProjName + '/README.md', TplReadme(ProjName, ProjName + ' React application'));
end;

procedure TWebPlugin.ScaffoldVue(const ProjName: string);
begin
  EnsureDir(ProjName + '/src');
  EnsureDir(ProjName + '/src/components');
  EnsureDir(ProjName + '/public');
  WriteFile(ProjName + '/package.json', TplPackageJsonVue(ProjName, ''));
  WriteFile(ProjName + '/index.html', TplHtmlSPA(ProjName, '/src/main.js', ''));
  WriteFile(ProjName + '/vite.config.js', TplViteConfig('vue'));
  WriteFile(ProjName + '/src/App.vue', TplJsVueApp(ProjName));
  WriteFile(ProjName + '/src/main.js',
    'import { createApp } from "vue";' + LineEnding +
    'import App from "./App.vue";' + LineEnding +
    'import "./style.css";' + LineEnding +
    'createApp(App).mount("#app");' + LineEnding);
  WriteFile(ProjName + '/src/style.css', TplCssReset);
  WriteFile(ProjName + '/.gitignore', TplGitignoreWeb);
  WriteFile(ProjName + '/README.md', TplReadme(ProjName, ProjName + ' Vue application'));
end;

procedure TWebPlugin.ScaffoldExpress(const ProjName, Port: string);
begin
  EnsureDir(ProjName + '/src/routes');
  EnsureDir(ProjName + '/src/middleware');
  EnsureDir(ProjName + '/public');
  WriteFile(ProjName + '/package.json', TplPackageJsonExpress(ProjName, ''));
  WriteFile(ProjName + '/src/server.js', TplJsExpress(Port));
  WriteFile(ProjName + '/src/routes/index.js', TplExpressRoute('index'));
  WriteFile(ProjName + '/public/index.html',
    TplHtmlPage(ProjName, 'app.js', 'style.css'));
  WriteFile(ProjName + '/public/style.css', TplCssReset);
  WriteFile(ProjName + '/.gitignore', TplGitignoreWeb);
  WriteFile(ProjName + '/README.md',
    TplReadme(ProjName, ProjName + ' Express.js API server'));
end;

procedure TWebPlugin.ScaffoldHtmx(const ProjName: string);
begin
  EnsureDir(ProjName + '/src');
  EnsureDir(ProjName + '/public');
  WriteFile(ProjName + '/package.json', TplPackageJsonExpress(ProjName, ''));
  WriteFile(ProjName + '/src/server.js', TplJsExpress('3000'));
  WriteFile(ProjName + '/public/index.html', TplHtmxPage(ProjName));
  WriteFile(ProjName + '/public/style.css', TplCssReset);
  WriteFile(ProjName + '/.gitignore', TplGitignoreWeb);
  WriteFile(ProjName + '/README.md',
    TplReadme(ProjName, ProjName + ' HTMX application'));
end;

procedure TWebPlugin.ScaffoldAlpine(const ProjName: string);
begin
  EnsureDir(ProjName + '/public');
  WriteFile(ProjName + '/package.json',
    TplPackageJson(ProjName, ProjName + ' Alpine.js app', '', '0.1.0'));
  WriteFile(ProjName + '/public/index.html', TplAlpinePage(ProjName));
  WriteFile(ProjName + '/public/style.css', TplCssReset);
  WriteFile(ProjName + '/.gitignore', TplGitignoreWeb);
  WriteFile(ProjName + '/README.md',
    TplReadme(ProjName, ProjName + ' Alpine.js application'));
end;

{ ============================================================
  Execute dispatch
  ============================================================ }

procedure TWebPlugin.Execute(const Keyword: string; Context: ICTMContext);
var
  R            : TWebResult;
  S1, S2, S3, S4: string;
  N            : Integer;
  BoolVal      : Boolean;
  Out_         : string;       { used by check / version }
  Pkgs         : array of string;   { used by install }
  NpxArgs      : array of string;   { used by npx }
begin
  { Keep runner CWD in sync with process CWD }
  FRunner.WorkDir := GetCurrentDir;

  { ---- Project setup ---- }

  if Keyword = 'init' then
  begin
    { web.init <name> [description] [author] [version] }
    S1 := RS(Context);
    S2 := ''; S3 := ''; S4 := '0.1.0';
    if Context.Current.Kind = tkString then S2 := RS(Context);
    if Context.Current.Kind = tkString then S3 := RS(Context);
    if Context.Current.Kind = tkString then S4 := RS(Context);
    EnsureDir(S1 + '/src');
    EnsureDir(S1 + '/public');
    EnsureDir(S1 + '/dist');
    WriteFile(S1 + '/package.json',
      TplPackageJson(S1, S2, S3, S4));
    Context.Print('[web.init] Created project: ' + S1);
    Exit;
  end

  else if Keyword = 'scaffold' then
  begin
    { web.scaffold <type> <name> [port]
      type: vanilla react vue express htmx alpine }
    S1 := LowerCase(RS(Context));   { framework }
    S2 := RS(Context);              { project name }
    S3 := '3000';
    if Context.Current.Kind = tkNumber then
      S3 := IntToStr(Context.EvalExpr.IVal);

    case S1 of
      'vanilla', 'js'     : ScaffoldVanilla(S2);
      'react', 'jsx'      : ScaffoldReact(S2);
      'vue'               : ScaffoldVue(S2);
      'express', 'node',
      'api', 'server'     : ScaffoldExpress(S2, S3);
      'htmx'              : ScaffoldHtmx(S2);
      'alpine'            : ScaffoldAlpine(S2);
      else
      begin
        Context.Print('[web.scaffold] Unknown type "' + S1 +
          '". Options: vanilla react vue express htmx alpine');
        Exit;
      end;
    end;
    Context.Print('[web.scaffold] ' + S1 + ' project scaffolded → ' + S2 + '/');
    Exit;
  end

  else if Keyword = 'check' then
  begin
    { web.check [dest] — print tool versions }
    Out_ := '';
    Out_ := Out_ + 'node:    ' + FRunner.NodeVersion + LineEnding;
    Out_ := Out_ + 'npm:     ' + FRunner.NpmVersion + LineEnding;
    if FRunner.HasSass    then Out_ := Out_ + 'sass:    ✓' + LineEnding
    else                       Out_ := Out_ + 'sass:    ✗ (npm install -g sass)' + LineEnding;
    if FRunner.HasEsbuild then Out_ := Out_ + 'esbuild: ✓' + LineEnding
    else                       Out_ := Out_ + 'esbuild: ✗ (npm install -g esbuild)' + LineEnding;
    R.OK := FRunner.HasNode; R.Output := Out_; R.ExitCode := 0;
    Store(R, Context, '');
    Exit;
  end

  { ---- HTML / CSS / JS authoring ---- }

  else if Keyword = 'page' then
  begin
    { web.page <file> <title> <entry.js> <style.css> }
    S1 := RS(Context);  { output file }
    S2 := RS(Context);  { title }
    S3 := RS(Context);  { JS entry }
    S4 := RS(Context);  { CSS file }
    WriteFile(S1, TplHtmlPage(S2, S3, S4));
    Context.Print('[web.page] Written: ' + S1);
    Exit;
  end

  else if Keyword = 'spa' then
  begin
    { web.spa <file> <title> <entry.js> <style.css> }
    S1 := RS(Context);
    S2 := RS(Context);
    S3 := RS(Context);
    S4 := RS(Context);
    WriteFile(S1, TplHtmlSPA(S2, S3, S4));
    Context.Print('[web.spa] Written: ' + S1);
    Exit;
  end

  else if Keyword = 'html' then
  begin
    { web.html <file> "<raw html content>" }
    S1 := RS(Context);  { file }
    S2 := RS(Context);  { content }
    WriteFile(S1, S2);
    Context.Print('[web.html] Written: ' + S1);
    Exit;
  end

  else if Keyword = 'css' then
  begin
    { web.css <file> [title] — write CSS reset + main }
    S1 := RS(Context);
    S2 := 'App';
    if Context.Current.Kind = tkString then S2 := RS(Context);
    WriteFile(S1, TplCssReset + LineEnding + TplCssMain(S2));
    Context.Print('[web.css] Written: ' + S1);
    Exit;
  end

  else if Keyword = 'scss' then
  begin
    { web.scss <file> [title] }
    S1 := RS(Context);
    S2 := 'App';
    if Context.Current.Kind = tkString then S2 := RS(Context);
    WriteFile(S1, TplScssMain(S2));
    Context.Print('[web.scss] Written: ' + S1);
    Exit;
  end

  else if Keyword = 'js' then
  begin
    { web.js <file> [name] — write JS module template }
    S1 := RS(Context);
    S2 := ChangeFileExt(ExtractFileName(S1), '');
    if Context.Current.Kind = tkString then S2 := RS(Context);
    WriteFile(S1, TplJsModule(S2));
    Context.Print('[web.js] Written: ' + S1);
    Exit;
  end

  else if Keyword = 'json' then
  begin
    { web.json <file> "<raw json>" }
    S1 := RS(Context);
    S2 := RS(Context);
    WriteFile(S1, S2);
    Context.Print('[web.json] Written: ' + S1);
    Exit;
  end

  else if Keyword = 'component' then
  begin
    { web.component <name> [type: react|vue|web] }
    S1 := RS(Context);  { component name }
    S2 := 'web';
    if Context.Current.Kind = tkString then S2 := LowerCase(RS(Context));
    case S2 of
      'react', 'jsx': WriteFile('src/components/' + S1 + '.jsx',
                                TplReactComponent(S1));
      'vue'         : WriteFile('src/components/' + S1 + '.vue',
                                TplVueComponent(S1));
      else            WriteFile('src/components/' + S1 + '.js',
                                TplWebComponent(S1));
    end;
    Context.Print('[web.component] Created: ' + S1 + ' (' + S2 + ')');
    Exit;
  end

  else if Keyword = 'reactcomp' then
  begin
    S1 := RS(Context);
    WriteFile('src/components/' + S1 + '.jsx', TplReactComponent(S1));
    Context.Print('[web.reactcomp] src/components/' + S1 + '.jsx');
    Exit;
  end

  else if Keyword = 'vuecomp' then
  begin
    S1 := RS(Context);
    WriteFile('src/components/' + S1 + '.vue', TplVueComponent(S1));
    Context.Print('[web.vuecomp] src/components/' + S1 + '.vue');
    Exit;
  end

  else if Keyword = 'webcomp' then
  begin
    S1 := RS(Context);
    WriteFile('src/components/' + S1 + '.js', TplWebComponent(S1));
    Context.Print('[web.webcomp] src/components/' + S1 + '.js');
    Exit;
  end

  else if Keyword = 'route' then
  begin
    { web.route <name> — create Express route file }
    S1 := RS(Context);
    WriteFile('src/routes/' + S1 + '.js', TplExpressRoute(S1));
    Context.Print('[web.route] src/routes/' + S1 + '.js');
    Exit;
  end

  { ---- Build tooling configs ---- }

  else if Keyword = 'viteconf' then
  begin
    S1 := 'vanilla';
    if Context.Current.Kind = tkString then S1 := RS(Context);
    WriteFile('vite.config.js', TplViteConfig(S1));
    Context.Print('[web.viteconf] vite.config.js');
    Exit;
  end

  else if Keyword = 'webpackconf' then
  begin
    S1 := 'src/index.js'; S2 := 'dist/bundle.js';
    if Context.Current.Kind = tkString then S1 := RS(Context);
    if Context.Current.Kind = tkString then S2 := RS(Context);
    WriteFile('webpack.config.cjs', TplWebpackConfig(S1, S2));
    Context.Print('[web.webpackconf] webpack.config.cjs');
    Exit;
  end

  else if Keyword = 'esbuildconf' then
  begin
    S1 := 'src/index.js'; S2 := 'dist/bundle.js'; S3 := 'esm';
    if Context.Current.Kind = tkString then S1 := RS(Context);
    if Context.Current.Kind = tkString then S2 := RS(Context);
    if Context.Current.Kind = tkString then S3 := RS(Context);
    WriteFile('build.js', TplEsbuildScript(S1, S2, S3));
    Context.Print('[web.esbuildconf] build.js');
    Exit;
  end

  else if Keyword = 'tsconfig' then
  begin
    WriteFile('tsconfig.json', TplTsConfig);
    Context.Print('[web.tsconfig] tsconfig.json');
    Exit;
  end

  else if Keyword = 'tailwindconf' then
  begin
    WriteFile('tailwind.config.js', TplTailwindConfig);
    Context.Print('[web.tailwindconf] tailwind.config.js');
    Exit;
  end

  else if Keyword = 'postcssconf' then
  begin
    WriteFile('postcss.config.js', TplPostcssConfig);
    Context.Print('[web.postcssconf] postcss.config.js');
    Exit;
  end

  else if Keyword = 'gitignore' then
  begin
    WriteFile('.gitignore', TplGitignoreWeb);
    Context.Print('[web.gitignore] .gitignore');
    Exit;
  end

  else if Keyword = 'readme' then
  begin
    S1 := ''; S2 := '';
    if Context.Current.Kind = tkString then S1 := RS(Context);
    if Context.Current.Kind = tkString then S2 := RS(Context);
    WriteFile('README.md', TplReadme(S1, S2));
    Context.Print('[web.readme] README.md');
    Exit;
  end

  { ---- npm / package management ---- }

  else if Keyword = 'install' then
  begin
    { web.install [package ...] [--dev] }
    SetLength(Pkgs, 0);
    BoolVal := False;
    while Context.Current.Kind in [tkString, tkIdentifier] do
    begin
      S1 := RS(Context);
      if (S1 = '--dev') or (S1 = '-D') then
        BoolVal := True
      else
      begin
        SetLength(Pkgs, Length(Pkgs) + 1);
        Pkgs[High(Pkgs)] := S1;
      end;
    end;
    if Length(Pkgs) = 0 then
      R := FRunner.Npm(['install'])
    else
      R := FRunner.NpmInstall(Pkgs, BoolVal);
    Store(R, Context, 'npm install OK');
    Exit;
  end

  else if Keyword = 'uninstall' then
  begin
    S1 := RS(Context);
    R := FRunner.NpmUninstall(S1);
    Store(R, Context, 'Uninstalled: ' + S1);
    Exit;
  end

  else if Keyword = 'run' then
  begin
    S1 := RS(Context);
    R := FRunner.NpmRun(S1);
    Store(R, Context, 'npm run ' + S1 + ' OK');
    Exit;
  end

  else if Keyword = 'build' then
  begin
    R := FRunner.NpmRun('build');
    Store(R, Context, 'Build OK');
    Exit;
  end

  else if Keyword = 'dev' then
  begin
    R := FRunner.NpmRun('dev');
    Store(R, Context, 'Dev server started');
    Exit;
  end

  else if Keyword = 'start' then
  begin
    R := FRunner.NpmRun('start');
    Store(R, Context, 'Started');
    Exit;
  end

  else if Keyword = 'test' then
  begin
    R := FRunner.NpmRun('test');
    Store(R, Context, 'Tests OK');
    Exit;
  end

  else if Keyword = 'lint' then
  begin
    R := FRunner.NpmRun('lint');
    Store(R, Context, 'Lint OK');
    Exit;
  end

  else if Keyword = 'npx' then
  begin
    { web.npx <command> [args...] }
    SetLength(NpxArgs, 0);
    while Context.Current.Kind in [tkString, tkIdentifier, tkNumber] do
    begin
      SetLength(NpxArgs, Length(NpxArgs) + 1);
      NpxArgs[High(NpxArgs)] := RS(Context);
    end;
    R := FRunner.Npx(NpxArgs);
    Store(R, Context, 'npx OK');
    Exit;
  end

  else if Keyword = 'exec' then
  begin
    { web.exec <npm-script> [dest] — alias for run }
    S1 := RS(Context);
    R := FRunner.NpmRun(S1);
    Store(R, Context, S1 + ' OK');
    Exit;
  end

  { ---- Compilation / bundling ---- }

  else if Keyword = 'compilescss' then
  begin
    { web.compilescss <input.scss> <output.css> [1=compressed] }
    S1 := RS(Context);  { input }
    S2 := RS(Context);  { output }
    BoolVal := False;
    if Context.Current.Kind = tkNumber then
      BoolVal := Context.EvalExpr.IVal <> 0;
    R := FRunner.SassCompile(S1, S2, BoolVal);
    Store(R, Context, 'SCSS compiled → ' + S2);
    Exit;
  end

  else if Keyword = 'bundle' then
  begin
    { web.bundle <entry> <output> [format: esm|cjs|iife] [1=minify] }
    S1 := RS(Context);  { entry }
    S2 := RS(Context);  { output }
    S3 := 'esm';
    if Context.Current.Kind = tkString then S3 := RS(Context);
    BoolVal := False;
    if Context.Current.Kind = tkNumber then
      BoolVal := Context.EvalExpr.IVal <> 0;
    R := FRunner.Esbuild(S1, S2, True, BoolVal, S3);
    Store(R, Context, 'Bundled → ' + S2);
    Exit;
  end

  else if Keyword = 'minify' then
  begin
    { web.minify <input> <output> [format] }
    S1 := RS(Context);
    S2 := RS(Context);
    S3 := 'esm';
    if Context.Current.Kind = tkString then S3 := RS(Context);
    R := FRunner.Esbuild(S1, S2, False, True, S3);
    Store(R, Context, 'Minified → ' + S2);
    Exit;
  end

  else if Keyword = 'serve' then
  begin
    { web.serve [port] [dir] }
    N  := RI(Context, 3000);
    S1 := 'public';
    if Context.Current.Kind = tkString then S1 := RS(Context);
    R := FRunner.ServeStatic(S1, N);
    Store(R, Context, 'Server stopped');
    Exit;
  end

  { ---- Info ---- }

  else if Keyword = 'version' then
  begin
    Out_ := 'node ' + FRunner.NodeVersion +
            '  npm ' + FRunner.NpmVersion;
    R.OK := True; R.Output := Out_; R.ExitCode := 0;
    Store(R, Context, '');
    Exit;
  end

  else if Keyword = 'env' then
  begin
    { web.env — list process env relevant to Node }
    R := FRunner.Node('-e', ['console.log(JSON.stringify(process.env,null,2))']);
    Store(R, Context, '');
    Exit;
  end;
end;

initialization
  PluginMgr.Register(TWebPlugin.Create);

end.
