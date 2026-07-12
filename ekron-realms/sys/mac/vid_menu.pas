unit vid_menu;

{$mode objfpc}{$H+}

interface

procedure VID_MenuInit; cdecl;
procedure VID_MenuDraw;
function  VID_MenuKey(key: Integer): PChar;

implementation

procedure VID_MenuInit; cdecl;
begin
end;

procedure VID_MenuDraw;
begin
end;

function VID_MenuKey(key: Integer): PChar;
begin
  Result := nil;
end;

end.
