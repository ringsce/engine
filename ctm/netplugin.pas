unit NetPlugin;

{ ============================================================
  CTM Network DSL Plugin
  ------------------------------------------------------------
  Namespace : net
  Keywords  : get   post  download  status

  Example CTM script
  ------------------
    net.get "https://api.example.com/status" body
    print body

    net.post "https://api.example.com/echo" "hello=world" resp
    print resp

    net.download "https://example.com/file.zip" "local.zip"
    net.status result     # stores last HTTP status code
  ============================================================ }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, fphttpclient, opensslsockets,
  CTMPluginAPI, PluginManager;

type
  TNetPlugin = class(TCTMPlugin)
  private
    FLastStatus: Integer;
  public
    function  Name: string; override;
    function  Namespace: string; override;
    function  Keywords: TStringArray; override;
    procedure Execute(const Keyword: string;
                      Context: ICTMContext); override;
  end;

implementation

function TNetPlugin.Name: string;
begin
  Result := 'Network DSL Plugin';
end;

function TNetPlugin.Namespace: string;
begin
  Result := 'net';
end;

function TNetPlugin.Keywords: TStringArray;
begin
  Result := TStringArray.Create('get', 'post', 'download', 'status');
end;

procedure TNetPlugin.Execute(const Keyword: string; Context: ICTMContext);
var
  URL, Body, Dest: string;
  A, B    : TCTMValue;
  HTTP    : TFPHTTPClient;
  SS      : TStringStream;
  FS      : TFileStream;
  R       : TCTMValue;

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
  FLastStatus := 0;

  if Keyword = 'get' then
  begin
    { net.get <url> [dest] }
    A   := Context.EvalExpr;
    URL := A.SVal;
    HTTP := TFPHTTPClient.Create(nil);
    SS   := TStringStream.Create('');
    try
      HTTP.AllowRedirect := True;
      HTTP.Get(URL, SS);
      FLastStatus := HTTP.ResponseStatusCode;
      R := CTMStr(SS.DataString);
    finally
      SS.Free;
      HTTP.Free;
    end;
    Store(R);
  end

  else if Keyword = 'post' then
  begin
    { net.post <url> <body> [dest] }
    A    := Context.EvalExpr;
    B    := Context.EvalExpr;
    URL  := A.SVal;
    Body := B.SVal;
    HTTP := TFPHTTPClient.Create(nil);
    SS   := TStringStream.Create('');
    try
      HTTP.AllowRedirect := True;
      HTTP.RequestBody   := TStringStream.Create(Body);
      HTTP.Post(URL, SS);
      FLastStatus := HTTP.ResponseStatusCode;
      R := CTMStr(SS.DataString);
    finally
      TStringStream(HTTP.RequestBody).Free;
      SS.Free;
      HTTP.Free;
    end;
    Store(R);
  end

  else if Keyword = 'download' then
  begin
    { net.download <url> <local-path> }
    A    := Context.EvalExpr;
    B    := Context.EvalExpr;
    URL  := A.SVal;
    Dest := B.SVal;
    HTTP := TFPHTTPClient.Create(nil);
    FS   := TFileStream.Create(Dest, fmCreate);
    try
      HTTP.AllowRedirect := True;
      HTTP.Get(URL, FS);
      FLastStatus := HTTP.ResponseStatusCode;
      Context.Print('[net.download] Saved ' + URL + ' → ' + Dest);
    finally
      FS.Free;
      HTTP.Free;
    end;
  end

  else if Keyword = 'status' then
  begin
    { net.status [dest] — last HTTP status code }
    R := CTMInt(FLastStatus);
    Store(R);
  end;
end;

initialization
  PluginMgr.Register(TNetPlugin.Create);

end.
