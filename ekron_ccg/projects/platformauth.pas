unit PlatformAuth;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils;

type
  TPlatformAuthResult = record
    Success: Boolean;
    Provider: string;          // 'gamecenter' or 'playgames'
    PlatformPlayerId: string;
    DisplayName: string;
    ErrorMessage: string;
  end;

  TPlatformAuthCallback = procedure(const AResult: TPlatformAuthResult) of object;

// Kicks off platform authentication (Game Center on iOS, Play Games on
// Android). The callback may be invoked from a different thread than the
// caller's (ObjC/JNI callbacks do); it is always delivered on the main
// thread via UpdatePlatformAuth instead, to keep callers simple.
procedure RequestPlatformAuthentication(ACallback: TPlatformAuthCallback);

// Call once per frame from the main loop; delivers any pending
// platform-auth result on the calling (main) thread.
procedure UpdatePlatformAuth;

{$IFDEF ANDROID}
// Called by MainActivity.kt over JNI once a Play Games sign-in attempt
// completes. Declared here, not just in platformauth_android.inc, because
// only the top-level library/program's own `exports` clause actually
// reaches the final .so's symbol table - a unit's `exports` doesn't.
// Params are plain Pointer/Byte/LongInt rather than jni.pas's proper
// JNIEnv/jobject/jstring types so this interface section doesn't need
// `jni` in its uses clause; platformauth_android.inc casts them back.
function Java_com_pedro_cardgame_MainActivity_nativeOnPlayGamesSignInResult(
  Env: Pointer; This: Pointer; Success: Byte;
  PlayerId, DisplayName, ErrorMsg: Pointer): LongInt; cdecl;
{$ENDIF}

implementation

var
  FLock: TRTLCriticalSection;
  FPendingCallback: TPlatformAuthCallback = nil;
  FPendingResult: TPlatformAuthResult;
  FHasPendingResult: Boolean = False;

// Called by the platform-specific implementations below (possibly from a
// non-main thread) to hand off a result for delivery on the main thread.
procedure EnqueueAuthResult(ACallback: TPlatformAuthCallback; const AResult: TPlatformAuthResult);
begin
  EnterCriticalSection(FLock);
  try
    FPendingCallback := ACallback;
    FPendingResult := AResult;
    FHasPendingResult := True;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

procedure UpdatePlatformAuth;
var
  ResultToFire: TPlatformAuthResult;
  CallbackToFire: TPlatformAuthCallback;
  ShouldFire: Boolean;
begin
  ShouldFire := False;
  EnterCriticalSection(FLock);
  try
    if FHasPendingResult then
    begin
      ResultToFire := FPendingResult;
      CallbackToFire := FPendingCallback;
      FHasPendingResult := False;
      FPendingCallback := nil;
      ShouldFire := True;
    end;
  finally
    LeaveCriticalSection(FLock);
  end;

  if ShouldFire and Assigned(CallbackToFire) then
    CallbackToFire(ResultToFire);
end;

{$if defined(ANDROID)}
  {$I platformauth_android.inc}
{$elseif defined(IOS) or defined(IPHONESIM)}
  {$I platformauth_ios.inc}
{$else}
procedure RequestPlatformAuthentication(ACallback: TPlatformAuthCallback);
var
  R: TPlatformAuthResult;
begin
  FillChar(R, SizeOf(R), 0);
  R.Success := False;
  R.ErrorMessage := 'No platform authentication provider on this platform.';
  EnqueueAuthResult(ACallback, R);
end;
{$endif}

initialization
  InitCriticalSection(FLock);

finalization
  DoneCriticalSection(FLock);

end.
