{ iOS Game Center bridge. The block-based GKLocalPlayer.authenticateHandler
  API is handled in platformauth_ios_shim.m (compiled with clang, see
  build_ios_macos.sh) - this side just declares the plain C entry point and
  the callback shape, and turns the shim's result into a TPlatformAuthResult
  delivered through the same queue every platform uses (EnqueueAuthResult,
  declared in platformauth.pas above this include). }

type
  TGameCenterCCallback = procedure(playerId, displayName, errorMessage: PAnsiChar); cdecl;

procedure Ekron_GameCenter_Authenticate(callback: TGameCenterCCallback); cdecl; external;

var
  FIOSPendingCallback: TPlatformAuthCallback;

procedure GameCenterResultBridge(playerId, displayName, errorMessage: PAnsiChar); cdecl;
var
  R: TPlatformAuthResult;
begin
  FillChar(R, SizeOf(R), 0);
  R.Provider := 'gamecenter';
  if playerId <> nil then
  begin
    R.Success := True;
    R.PlatformPlayerId := StrPas(playerId);
    R.DisplayName := StrPas(displayName);
  end
  else
  begin
    R.Success := False;
    if errorMessage <> nil then
      R.ErrorMessage := StrPas(errorMessage)
    else
      R.ErrorMessage := 'Game Center authentication failed';
  end;
  EnqueueAuthResult(FIOSPendingCallback, R);
end;

procedure RequestPlatformAuthentication(ACallback: TPlatformAuthCallback);
begin
  FIOSPendingCallback := ACallback;
  Ekron_GameCenter_Authenticate(@GameCenterResultBridge);
end;
