unit APIConfig;

{$mode objfpc}{$H+}

interface

type
  TAPIPattern = (
    apStandard,      // /api/auth/login, /api/auth/register
    apSimple,        // /login, /register
    apVersioned,     // /api/v1/login, /api/v1/register
    apAuthPrefix,    // /auth/login, /auth/register
    apCustom         // Custom endpoints
  );

  TAPIConfig = record
    BaseURL: string;
    LoginEndpoint: string;
    RegisterEndpoint: string;
    LogoutEndpoint: string;

    // Request field names
    UsernameField: string;
    PasswordField: string;
    EmailField: string;

    // Response field names
    SuccessField: string;
    TokenField: string;
    UserIdField: string;
    MessageField: string;
    ErrorField: string;
  end;

function GetAPIConfig(APattern: TAPIPattern): TAPIConfig;

implementation

function GetAPIConfig(APattern: TAPIPattern): TAPIConfig;
begin
  Result.BaseURL := 'https://ringscejs.gleentech.com';

  // Default field names
  Result.UsernameField := 'username';
  Result.PasswordField := 'password';
  Result.EmailField := 'email';
  Result.SuccessField := 'success';
  Result.TokenField := 'token';
  Result.UserIdField := 'userId';
  Result.MessageField := 'message';
  Result.ErrorField := 'error';

  case APattern of
    apStandard:
    begin
      Result.LoginEndpoint := '/api/auth/login';
      Result.RegisterEndpoint := '/api/auth/register';
      Result.LogoutEndpoint := '/api/auth/logout';
    end;

    apSimple:
    begin
      Result.LoginEndpoint := '/login';
      Result.RegisterEndpoint := '/register';
      Result.LogoutEndpoint := '/logout';
    end;

    apVersioned:
    begin
      Result.LoginEndpoint := '/api/v1/login';
      Result.RegisterEndpoint := '/api/v1/register';
      Result.LogoutEndpoint := '/api/v1/logout';
    end;

    apAuthPrefix:
    begin
      Result.LoginEndpoint := '/auth/login';
      Result.RegisterEndpoint := '/auth/register';
      Result.LogoutEndpoint := '/auth/logout';
    end;

    apCustom:
    begin
      // Fill these in based on actual API
      Result.LoginEndpoint := '/custom/login';
      Result.RegisterEndpoint := '/custom/register';
      Result.LogoutEndpoint := '/custom/logout';
    end;
  end;
end;

end.

{
  USAGE:

  In LoginManager.pas, replace hardcoded endpoints with:

  uses APIConfig;

  var
    Config: TAPIConfig;

  begin
    Config := GetAPIConfig(apStandard); // Choose the pattern
    FBaseURL := Config.BaseURL;
    // Use Config.LoginEndpoint instead of '/api/auth/login'
  end;

  COMMON PATTERNS:

  1. REST API Standard:
     - POST /api/auth/login
     - POST /api/auth/register
     - POST /api/auth/logout

  2. Simple:
     - POST /login
     - POST /register
     - POST /logout

  3. Laravel/PHP Common:
     - POST /api/login
     - POST /api/register
     - POST /api/logout

  4. Node.js/Express Common:
     - POST /auth/login
     - POST /auth/signup
     - POST /auth/logout

  5. Django Common:
     - POST /api/token/
     - POST /api/users/
     - POST /api/token/logout/
}
