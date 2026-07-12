unit nativebridge;

{$mode delphi}

interface

uses
  dynlibs;

// Shared convention for loading native C/C++/Objective-C "bridge"
// libraries (.dylib/.so/.dll) built outside FPC's own compiler - see
// bridges.md at the repo root. Every bridge loaded this way is expected
// to expose plain extern "C" / cdecl entry points; this unit does no
// marshalling beyond the raw LoadLibrary/GetProcedureAddress/UnloadLibrary
// calls themselves.
//
// No logging here by design - callers decide how/whether to report a
// missing or unloadable bridge, since the right behavior varies (a
// required bridge should probably be fatal, an optional one like the Qt6
// launcher should silently fall back to something else).

function NativeBridge_Load(const libname: PChar): TLibHandle;
function NativeBridge_GetProc(lib: TLibHandle; const procname: PChar): Pointer;
procedure NativeBridge_Unload(lib: TLibHandle);

// Convenience: load libname and look up procname in one call. Returns nil
// (and leaves lib = 0) if either step fails. If the library loaded but the
// proc lookup failed, the library is unloaded again before returning -
// there's nothing useful a caller can do with a handle to a bridge that
// doesn't have the one entry point it asked for.
function NativeBridge_LoadProc(const libname, procname: PChar; out lib: TLibHandle): Pointer;

implementation

function NativeBridge_Load(const libname: PChar): TLibHandle;
begin
  Result := dynlibs.LoadLibrary(libname);
end;

function NativeBridge_GetProc(lib: TLibHandle; const procname: PChar): Pointer;
begin
  if lib = 0 then
    Result := nil
  else
    Result := dynlibs.GetProcedureAddress(lib, procname);
end;

procedure NativeBridge_Unload(lib: TLibHandle);
begin
  if lib <> 0 then
    dynlibs.UnloadLibrary(lib);
end;

function NativeBridge_LoadProc(const libname, procname: PChar; out lib: TLibHandle): Pointer;
begin
  Result := nil;
  lib := NativeBridge_Load(libname);
  if lib = 0 then
    Exit;

  Result := NativeBridge_GetProc(lib, procname);
  if not Assigned(Result) then
  begin
    NativeBridge_Unload(lib);
    lib := 0;
  end;
end;

end.
