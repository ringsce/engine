unit LoginManager;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fphttpclient, opensslsockets, fpjson, jsonparser;

type
  { TLoginResponse }
  TLoginResponse = record
    Success: Boolean;
    Token: string;
    UserId: string;
    Username: string;
    ErrorMessage: string;
    RawResponse: string;
  end;

  { TRegisterResponse }
  TRegisterResponse = record
    Success: Boolean;
    UserId: string;
    ErrorMessage: string;
    RawResponse: string;
  end;

  { TLoginManager }
  TLoginManager = class
  private
    FBaseURL: string;
    FToken: string;
    FUserId: string;
    FUsername: string;
    FLoginEndpoint: string;
    FRegisterEndpoint: string;
    FDebugMode: Boolean;
    function DoHTTPRequest(const AMethod, AEndpoint: string; const AData: string = ''): string;
    function ParseLoginResponse(const AResponse: string; const AUsername: string): TLoginResponse;
    function ParseRegisterResponse(const AResponse: string): TRegisterResponse;
  public
    constructor Create(const ABaseURL: string = 'https://ringscejs.gleentech.com');
    destructor Destroy; override;

    // Configuration
    procedure SetEndpoints(const ALogin, ARegister: string);
    procedure SetDebugMode(AEnabled: Boolean);

    // Authentication methods
    function Login(const AUsername, APassword: string): TLoginResponse;
    function Register(const AUsername, APassword, AEmail: string): TRegisterResponse;
    function Logout: Boolean;

    // Auto-detection (tries common endpoints)
    function AutoDetectAndLogin(const AUsername, APassword: string): TLoginResponse;

    // Session management
    function IsLoggedIn: Boolean;
    procedure SaveSession(const AFileName: string);
    function LoadSession(const AFileName: string): Boolean;

    // Properties
    property Token: string read FToken;
    property UserId: string read FUserId;
    property Username: string read FUsername;
    property BaseURL: string read FBaseURL write FBaseURL;
    property LoginEndpoint: string read FLoginEndpoint write FLoginEndpoint;
    property RegisterEndpoint: string read FRegisterEndpoint write FRegisterEndpoint;
    property DebugMode: Boolean read FDebugMode write SetDebugMode;
  end;

implementation

{ TLoginManager }

constructor TLoginManager.Create(const ABaseURL: string);
begin
  inherited Create;
  FBaseURL := ABaseURL;
  FToken := '';
  FUserId := '';
  FUsername := '';
  FLoginEndpoint := '/api/auth/login';  // Default
  FRegisterEndpoint := '/api/auth/register';  // Default
  FDebugMode := False;
end;

destructor TLoginManager.Destroy;
begin
  inherited Destroy;
end;

procedure TLoginManager.SetEndpoints(const ALogin, ARegister: string);
begin
  FLoginEndpoint := ALogin;
  FRegisterEndpoint := ARegister;
end;

procedure TLoginManager.SetDebugMode(AEnabled: Boolean);
begin
  FDebugMode := AEnabled;
end;

function TLoginManager.DoHTTPRequest(const AMethod, AEndpoint: string; const AData: string): string;
var
  Client: TFPHTTPClient;
  URL: string;
begin
  Result := '';
  Client := TFPHTTPClient.Create(nil);
  try
    // Set headers
    Client.AddHeader('Content-Type', 'application/json');
    Client.AddHeader('Accept', 'application/json');
    Client.AddHeader('User-Agent', 'RingsCEJ-Client/1.0');

    // Add authorization token if available
    if FToken <> '' then
      Client.AddHeader('Authorization', 'Bearer ' + FToken);

    // Build full URL
    URL := FBaseURL + AEndpoint;

    if FDebugMode then
    begin
      WriteLn('=== HTTP Request ===');
      WriteLn('Method: ', AMethod);
      WriteLn('URL: ', URL);
      WriteLn('Data: ', AData);
    end;

    // Make request
    try
      if AMethod = 'POST' then
      begin
        Client.RequestBody := TStringStream.Create(AData);
        try
          Result := Client.Post(URL);
        finally
          Client.RequestBody.Free;
        end;
      end
      else if AMethod = 'GET' then
        Result := Client.Get(URL)
      else if AMethod = 'PUT' then
      begin
        Client.RequestBody := TStringStream.Create(AData);
        try
          Result := Client.Put(URL);
        finally
          Client.RequestBody.Free;
        end;
      end
      else if AMethod = 'DELETE' then
        Result := Client.Delete(URL);

      if FDebugMode then
      begin
        WriteLn('Response Code: ', Client.ResponseStatusCode);
        WriteLn('Response: ', Result);
        WriteLn('===================');
      end;

    except
      on E: Exception do
      begin
        if FDebugMode then
          WriteLn('HTTP Error: ', E.Message);
        Result := Format('{"error": "%s", "success": false}', [E.Message]);
      end;
    end;
  finally
    Client.Free;
  end;
end;

function TLoginManager.ParseLoginResponse(const AResponse: string; const AUsername: string): TLoginResponse;
var
  JSONResponse: TJSONData;
  JSONObj: TJSONObject;
begin
  Result.Success := False;
  Result.Token := '';
  Result.UserId := '';
  Result.Username := '';
  Result.ErrorMessage := '';
  Result.RawResponse := AResponse;

  if AResponse = '' then
  begin
    Result.ErrorMessage := 'Empty response from server';
    Exit;
  end;

  try
    JSONResponse := GetJSON(AResponse);
    try
      if Assigned(JSONResponse) and (JSONResponse is TJSONObject) then
      begin
        JSONObj := TJSONObject(JSONResponse);

        // Try multiple common response formats

        // Check for success field
        if JSONObj.IndexOfName('success') >= 0 then
          Result.Success := JSONObj.Get('success', False)
        else if JSONObj.IndexOfName('status') >= 0 then
          Result.Success := (JSONObj.Get('status', '') = 'success')
        else if JSONObj.IndexOfName('token') >= 0 then
          Result.Success := True;  // If we got a token, assume success

        if Result.Success then
        begin
          // Get token (try multiple field names)
          if JSONObj.IndexOfName('token') >= 0 then
            Result.Token := JSONObj.Get('token', '')
          else if JSONObj.IndexOfName('access_token') >= 0 then
            Result.Token := JSONObj.Get('access_token', '')
          else if JSONObj.IndexOfName('accessToken') >= 0 then
            Result.Token := JSONObj.Get('accessToken', '');

          // Get user ID
          if JSONObj.IndexOfName('userId') >= 0 then
            Result.UserId := JSONObj.Get('userId', '')
          else if JSONObj.IndexOfName('user_id') >= 0 then
            Result.UserId := JSONObj.Get('user_id', '')
          else if JSONObj.IndexOfName('id') >= 0 then
            Result.UserId := IntToStr(JSONObj.Get('id', 0));

          Result.Username := AUsername;

          // Store in session
          FToken := Result.Token;
          FUserId := Result.UserId;
          FUsername := Result.Username;
        end
        else
        begin
          // Get error message
          if JSONObj.IndexOfName('message') >= 0 then
            Result.ErrorMessage := JSONObj.Get('message', 'Login failed')
          else if JSONObj.IndexOfName('error') >= 0 then
            Result.ErrorMessage := JSONObj.Get('error', 'Login failed')
          else if JSONObj.IndexOfName('msg') >= 0 then
            Result.ErrorMessage := JSONObj.Get('msg', 'Login failed')
          else
            Result.ErrorMessage := 'Login failed';
        end;
      end;
    finally
      JSONResponse.Free;
    end;
  except
    on E: Exception do
    begin
      Result.ErrorMessage := 'Failed to parse response: ' + E.Message;
      if FDebugMode then
        WriteLn('Parse Error: ', E.Message, ' - Response: ', AResponse);
    end;
  end;
end;

function TLoginManager.ParseRegisterResponse(const AResponse: string): TRegisterResponse;
var
  JSONResponse: TJSONData;
  JSONObj: TJSONObject;
begin
  Result.Success := False;
  Result.UserId := '';
  Result.ErrorMessage := '';
  Result.RawResponse := AResponse;

  if AResponse = '' then
  begin
    Result.ErrorMessage := 'Empty response from server';
    Exit;
  end;

  try
    JSONResponse := GetJSON(AResponse);
    try
      if Assigned(JSONResponse) and (JSONResponse is TJSONObject) then
      begin
        JSONObj := TJSONObject(JSONResponse);

        if JSONObj.Get('success', False) or (JSONObj.Get('status', '') = 'success') then
        begin
          Result.Success := True;
          Result.UserId := JSONObj.Get('userId', JSONObj.Get('user_id', ''));
        end
        else
        begin
          Result.ErrorMessage := JSONObj.Get('message', JSONObj.Get('error', 'Registration failed'));
        end;
      end;
    finally
      JSONResponse.Free;
    end;
  except
    on E: Exception do
      Result.ErrorMessage := 'Failed to parse response: ' + E.Message;
  end;
end;

function TLoginManager.Login(const AUsername, APassword: string): TLoginResponse;
var
  JSONData: TJSONObject;
  RequestData: string;
  ResponseStr: string;
begin
  // Create JSON request
  JSONData := TJSONObject.Create;
  try
    JSONData.Add('username', AUsername);
    JSONData.Add('password', APassword);
    RequestData := JSONData.AsJSON;
  finally
    JSONData.Free;
  end;

  // Make login request
  ResponseStr := DoHTTPRequest('POST', FLoginEndpoint, RequestData);

  // Parse response
  Result := ParseLoginResponse(ResponseStr, AUsername);
end;

function TLoginManager.Register(const AUsername, APassword, AEmail: string): TRegisterResponse;
var
  JSONData: TJSONObject;
  RequestData: string;
  ResponseStr: string;
begin
  // Create JSON request
  JSONData := TJSONObject.Create;
  try
    JSONData.Add('username', AUsername);
    JSONData.Add('password', APassword);
    JSONData.Add('email', AEmail);
    RequestData := JSONData.AsJSON;
  finally
    JSONData.Free;
  end;

  // Make register request
  ResponseStr := DoHTTPRequest('POST', FRegisterEndpoint, RequestData);

  // Parse response
  Result := ParseRegisterResponse(ResponseStr);
end;

function TLoginManager.AutoDetectAndLogin(const AUsername, APassword: string): TLoginResponse;
var
  Endpoints: array[0..6] of string = (
    '/api/auth/login',
    '/login',
    '/api/login',
    '/api/v1/login',
    '/auth/login',
    '/api/v1/auth/login',
    '/user/login'
  );
  i: Integer;
  OldEndpoint: string;
begin
  OldEndpoint := FLoginEndpoint;

  WriteLn('Auto-detecting login endpoint...');

  for i := Low(Endpoints) to High(Endpoints) do
  begin
    WriteLn('Trying: ', Endpoints[i]);
    FLoginEndpoint := Endpoints[i];
    Result := Login(AUsername, APassword);

    if Result.Success or (Result.ErrorMessage <> '') and
       (Pos('404', Result.ErrorMessage) = 0) and
       (Pos('not found', LowerCase(Result.ErrorMessage)) = 0) then
    begin
      WriteLn('Found working endpoint: ', Endpoints[i]);
      Exit;  // Found working endpoint
    end;
  end;

  // Restore original if nothing worked
  FLoginEndpoint := OldEndpoint;
  Result.ErrorMessage := 'Could not auto-detect login endpoint';
end;

function TLoginManager.Logout: Boolean;
begin
  FToken := '';
  FUserId := '';
  FUsername := '';
  Result := True;
end;

function TLoginManager.IsLoggedIn: Boolean;
begin
  Result := (FToken <> '') and (FUserId <> '');
end;

procedure TLoginManager.SaveSession(const AFileName: string);
var
  SessionFile: TextFile;
begin
  AssignFile(SessionFile, AFileName);
  try
    Rewrite(SessionFile);
    WriteLn(SessionFile, FToken);
    WriteLn(SessionFile, FUserId);
    WriteLn(SessionFile, FUsername);
    CloseFile(SessionFile);
  except
    on E: Exception do
      WriteLn('Failed to save session: ', E.Message);
  end;
end;

function TLoginManager.LoadSession(const AFileName: string): Boolean;
var
  SessionFile: TextFile;
begin
  Result := False;

  if not FileExists(AFileName) then
    Exit;

  AssignFile(SessionFile, AFileName);
  try
    Reset(SessionFile);
    ReadLn(SessionFile, FToken);
    ReadLn(SessionFile, FUserId);
    ReadLn(SessionFile, FUsername);
    CloseFile(SessionFile);
    Result := True;
  except
    on E: Exception do
    begin
      WriteLn('Failed to load session: ', E.Message);
      Result := False;
    end;
  end;
end;

end.
