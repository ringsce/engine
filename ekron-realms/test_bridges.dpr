program test_bridges;

{$mode delphi}

// Standalone proof that the C/C++/Objective-C native-bridge pattern works
// end to end: build_bridge_examples_mac_aarch64.sh's three dylibs, loaded
// here via game/qcommon/nativebridge.pas. See bridges.md for the pattern
// itself; this program isn't part of the engine, it's just verification.

uses
  SysUtils, dynlibs, nativebridge;

type
  TCBridgeAdd = function(a, b: Integer): Integer; cdecl;
  TCBridgeDot3 = function(a, b: PDouble): Double; cdecl;
  TCppBridgeGreet = function(name: PAnsiChar): PAnsiChar; cdecl;
  TCppBridgeFreeString = procedure(s: PAnsiChar); cdecl;
  TObjcBridgeOsVersion = function: PAnsiChar; cdecl;
  TObjcBridgeFreeString = procedure(s: PAnsiChar); cdecl;

var
  lib: TLibHandle;
  cAdd: TCBridgeAdd;
  cDot3: TCBridgeDot3;
  cppGreet: TCppBridgeGreet;
  cppFreeString: TCppBridgeFreeString;
  objcOsVersion: TObjcBridgeOsVersion;
  objcFreeString: TObjcBridgeFreeString;
  v1, v2: array[0..2] of Double;
  greetResult: PAnsiChar;
  versionResult: PAnsiChar;
begin
  WriteLn('=== C bridge (libcbridge_example.dylib) ===');
  cAdd := TCBridgeAdd(nativebridge.NativeBridge_LoadProc(
    'libcbridge_example.dylib', 'c_bridge_add', lib));
  if Assigned(cAdd) then
  begin
    WriteLn('  c_bridge_add(3, 4) = ', cAdd(3, 4));
    cDot3 := TCBridgeDot3(nativebridge.NativeBridge_GetProc(lib, 'c_bridge_dot3'));
    if Assigned(cDot3) then
    begin
      v1[0] := 1; v1[1] := 2; v1[2] := 3;
      v2[0] := 4; v2[1] := 5; v2[2] := 6;
      WriteLn('  c_bridge_dot3((1,2,3), (4,5,6)) = ', cDot3(@v1[0], @v2[0]):0:2);
    end;
    nativebridge.NativeBridge_Unload(lib);
  end
  else
    WriteLn('  FAILED to load libcbridge_example.dylib');

  WriteLn('=== C++ bridge (libcppbridge_example.dylib) ===');
  cppGreet := TCppBridgeGreet(nativebridge.NativeBridge_LoadProc(
    'libcppbridge_example.dylib', 'cpp_bridge_greet', lib));
  if Assigned(cppGreet) then
  begin
    cppFreeString := TCppBridgeFreeString(nativebridge.NativeBridge_GetProc(lib, 'cpp_bridge_free_string'));
    greetResult := cppGreet('Pedro');
    WriteLn('  ', AnsiString(greetResult));
    if Assigned(cppFreeString) then
      cppFreeString(greetResult);
    nativebridge.NativeBridge_Unload(lib);
  end
  else
    WriteLn('  FAILED to load libcppbridge_example.dylib');

  WriteLn('=== Objective-C bridge (libobjcbridge_example.dylib) ===');
  objcOsVersion := TObjcBridgeOsVersion(nativebridge.NativeBridge_LoadProc(
    'libobjcbridge_example.dylib', 'objc_bridge_os_version', lib));
  if Assigned(objcOsVersion) then
  begin
    objcFreeString := TObjcBridgeFreeString(nativebridge.NativeBridge_GetProc(lib, 'objc_bridge_free_string'));
    versionResult := objcOsVersion();
    WriteLn('  macOS version: ', AnsiString(versionResult));
    if Assigned(objcFreeString) then
      objcFreeString(versionResult);
    nativebridge.NativeBridge_Unload(lib);
  end
  else
    WriteLn('  FAILED to load libobjcbridge_example.dylib');
end.
