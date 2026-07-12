{ Android Play Games bridge.

  Pascal -> Java: calls the static `requestPlayGamesSignIn()` method on
  MainActivity (android/app/src/main/java/com/pedro/cardgame/MainActivity.kt)
  via a plain zero-argument JNI call, obtaining the JNIEnv/Activity through
  SDL's own SDL_AndroidGetJNIEnv/SDL_AndroidGetActivity (declared in
  SDL2's sdlsystem.inc, already pulled in via `uses SDL2;` in ccg_sdl.lpr).

  Java -> Pascal: MainActivity.kt calls the JNI-exported
  Java_..._nativeOnPlayGamesSignInResult (declared in this unit's interface
  section so ccg_sdl.lpr's `exports` clause can re-export it - a unit's own
  `exports` doesn't reach the final library's symbol table) once
  GamesSignInClient's sign-in attempt completes.

  UNVERIFIED: this FPC installation has no prebuilt RTL for -Tandroid and
  can't currently bootstrap one (see build_android.sh's comments on the
  NDK/ld issue), so this file has never actually been compiled. Written to
  the same JNI conventions as the rest of this bridge, but treat it with
  less confidence than the iOS side until it's built for real. }

uses
  jni;

var
  FAndroidPendingCallback: TPlatformAuthCallback;

procedure RequestPlatformAuthentication(ACallback: TPlatformAuthCallback);
var
  Env: PJNIEnv;
  Activity: jobject;
  ActivityClass: jclass;
  MethodID: jmethodID;
  R: TPlatformAuthResult;
begin
  FAndroidPendingCallback := ACallback;

  Env := PJNIEnv(SDL_AndroidGetJNIEnv());
  Activity := jobject(SDL_AndroidGetActivity());
  if (Env = nil) or (Activity = nil) then
  begin
    FillChar(R, SizeOf(R), 0);
    R.Provider := 'playgames';
    R.Success := False;
    R.ErrorMessage := 'SDL_AndroidGetJNIEnv/GetActivity unavailable.';
    EnqueueAuthResult(ACallback, R);
    Exit;
  end;

  ActivityClass := Env^^.GetObjectClass(Env, Activity);
  MethodID := Env^^.GetStaticMethodID(Env, ActivityClass, 'requestPlayGamesSignIn', '()V');
  if MethodID <> nil then
    Env^^.CallStaticVoidMethod(Env, ActivityClass, MethodID)
  else
  begin
    FillChar(R, SizeOf(R), 0);
    R.Provider := 'playgames';
    R.Success := False;
    R.ErrorMessage := 'MainActivity.requestPlayGamesSignIn() not found.';
    EnqueueAuthResult(ACallback, R);
  end;
end;

function Java_com_pedro_cardgame_MainActivity_nativeOnPlayGamesSignInResult(
  Env: Pointer; This: Pointer; Success: Byte;
  PlayerId, DisplayName, ErrorMsg: Pointer): LongInt; cdecl;
var
  JEnv: PJNIEnv;
  R: TPlatformAuthResult;
  CStr: PAnsiChar;

  function JStringToStr(S: Pointer): string;
  var
    C: PAnsiChar;
  begin
    Result := '';
    if S = nil then Exit;
    C := JEnv^^.GetStringUTFChars(JEnv, jstring(S), nil);
    if C <> nil then
    begin
      Result := StrPas(C);
      JEnv^^.ReleaseStringUTFChars(JEnv, jstring(S), C);
    end;
  end;

begin
  JEnv := PJNIEnv(Env);
  FillChar(R, SizeOf(R), 0);
  R.Provider := 'playgames';
  R.Success := Success <> 0;

  if R.Success then
  begin
    R.PlatformPlayerId := JStringToStr(PlayerId);
    R.DisplayName := JStringToStr(DisplayName);
  end
  else
  begin
    R.ErrorMessage := JStringToStr(ErrorMsg);
    if R.ErrorMessage = '' then
      R.ErrorMessage := 'Play Games sign-in failed';
  end;

  EnqueueAuthResult(FAndroidPendingCallback, R);
  Result := 0;
end;
