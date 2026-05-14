unit PluginManager;

{ ============================================================
  CTM Plugin Manager
  ------------------------------------------------------------
  Maintains a registry of TCTMPlugin instances.
  The interpreter calls FindPlugin() for every keyword token
  it does not know natively. If a plugin handles it, Execute
  is delegated there; otherwise the interpreter raises an error.

  Usage
  -----
    // At start-up, register all built-in plugins:
    PluginManager.Register(TMathPlugin.Create);
    PluginManager.Register(TStringPlugin.Create);

    // In the parser keyword branch:
    Handler := PluginManager.FindPlugin(Token.Value);
    if Handler <> nil then
      Handler.Execute(StripNamespace(Token.Value), Context)
    else
      raise Exception.Create('Unknown keyword: ' + Token.Value);
  ============================================================ }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, CTMPluginAPI;

type
  TPluginManager = class
  private
    FPlugins: TList;          // list of TCTMPlugin instances
    FKeyMap : TStringList;    // keyword → plugin index

    function  PluginAt(I: Integer): TCTMPlugin;
    procedure BuildKeyMap(Plugin: TCTMPlugin);
  public
    constructor Create;
    destructor  Destroy; override;

    { Register a plugin (takes ownership) }
    procedure Register(Plugin: TCTMPlugin);

    { Return the plugin that handles this keyword, or nil }
    function  FindPlugin(const Keyword: string): TCTMPlugin;

    { True if any plugin handles the keyword }
    function  Handles(const Keyword: string): Boolean;

    { Strip namespace prefix from a keyword ('math.sqrt' → 'sqrt') }
    function  StripNamespace(const Keyword: string): string;

    { Print all registered plugins and their keywords to stdout }
    procedure ListPlugins;

    { Initialize / Finalize all plugins }
    procedure InitAll;
    procedure FinalizeAll;

    { Number of registered plugins }
    function  Count: Integer;
  end;

{ Global singleton — initialized in the main program }
var
  PluginMgr: TPluginManager;

implementation

constructor TPluginManager.Create;
begin
  inherited Create;
  FPlugins          := TList.Create;
  FKeyMap           := TStringList.Create;
  FKeyMap.Sorted    := True;
  FKeyMap.Duplicates := dupError;
end;

destructor TPluginManager.Destroy;
var
  I: Integer;
begin
  for I := 0 to FPlugins.Count - 1 do
    TCTMPlugin(FPlugins[I]).Free;
  FPlugins.Free;
  FKeyMap.Free;
  inherited Destroy;
end;

function TPluginManager.PluginAt(I: Integer): TCTMPlugin;
begin
  Result := TCTMPlugin(FPlugins[I]);
end;

procedure TPluginManager.BuildKeyMap(Plugin: TCTMPlugin);
var
  KW  : string;
  Full: string;
  Keys: TStringArray;
begin
  Keys := Plugin.Keywords;
  for KW in Keys do
  begin
    if Plugin.Namespace <> '' then
      Full := Plugin.Namespace + '.' + KW
    else
      Full := KW;

    { Store the plugin index as the object pointer so lookup is O(log n) }
    try
      FKeyMap.AddObject(LowerCase(Full), TObject(PtrUInt(FPlugins.Count - 1)));
    except
      on E: EStringListError do
        WriteLn('Warning: keyword "', Full, '" already registered — skipping duplicate.');
    end;
  end;
end;

procedure TPluginManager.Register(Plugin: TCTMPlugin);
begin
  if Plugin = nil then Exit;
  FPlugins.Add(Plugin);
  BuildKeyMap(Plugin);
end;

function TPluginManager.FindPlugin(const Keyword: string): TCTMPlugin;
var
  Idx: Integer;
begin
  Idx := FKeyMap.IndexOf(LowerCase(Keyword));
  if Idx >= 0 then
    Result := PluginAt(PtrUInt(FKeyMap.Objects[Idx]))
  else
    Result := nil;
end;

function TPluginManager.Handles(const Keyword: string): Boolean;
begin
  Result := FKeyMap.IndexOf(LowerCase(Keyword)) >= 0;
end;

function TPluginManager.StripNamespace(const Keyword: string): string;
var
  P: Integer;
begin
  P := Pos('.', Keyword);
  if P > 0 then
    Result := Copy(Keyword, P + 1, MaxInt)
  else
    Result := Keyword;
end;

procedure TPluginManager.ListPlugins;
var
  I  : Integer;
  P  : TCTMPlugin;
  KW : string;
  Keys: TStringArray;
begin
  WriteLn('');
  WriteLn('Registered CTM plugins (', FPlugins.Count, '):');
  WriteLn('');
  for I := 0 to FPlugins.Count - 1 do
  begin
    P := PluginAt(I);
    Write('  [', I + 1, '] ', P.Name);
    if P.Namespace <> '' then
      Write(' (namespace: ', P.Namespace, ')');
    WriteLn('');

    Keys := P.Keywords;
    for KW in Keys do
    begin
      if P.Namespace <> '' then
        WriteLn('       • ', P.Namespace, '.', KW)
      else
        WriteLn('       • ', KW);
    end;
  end;
  WriteLn('');
end;

procedure TPluginManager.InitAll;
var
  I: Integer;
begin
  for I := 0 to FPlugins.Count - 1 do
    PluginAt(I).Initialize;
end;

procedure TPluginManager.FinalizeAll;
var
  I: Integer;
begin
  for I := 0 to FPlugins.Count - 1 do
    PluginAt(I).Finalize;
end;

function TPluginManager.Count: Integer;
begin
  Result := FPlugins.Count;
end;

initialization
  PluginMgr := TPluginManager.Create;

finalization
  PluginMgr.Free;

end.
