program realms;

{$IFDEF FPC}
  {$MODE Delphi}
{$ENDIF}

uses
  SysUtils,
  {$IFDEF MSWINDOWS}
  sys_win   in 'sys/win/sys_win.pas',
  vid_dll   in 'sys/win/vid_dll.pas',
  snd_win   in 'sys/win/snd_win.pas',
  in_win    in 'sys/win/in_win.pas',
  q_shwin   in 'sys/win/q_shwin.pas',
  net_wins  in 'sys/win/net_wins.pas',
  vid_menu  in 'sys/win/vid_menu.pas',
  ConProc   in 'sys/win/ConProc.pas',
  {$ENDIF}
  {$IFDEF LINUX}
  sys_linux   in 'sys/linux/sys_linux.pas',
  vid_so      in 'sys/linux/vid_so.pas',
  snd_sdl     in 'sys/linux/snd_sdl.pas',
  in_linux    in 'sys/linux/in_linux.pas',
  q_shlinux   in 'sys/linux/q_shlinux.pas',
  net_udp     in 'sys/linux/net_udp.pas',
  vid_menu    in 'sys/linux/vid_menu.pas',
  glob        in 'sys/linux/glob.pas',
  rw_linux_h  in 'sys/linux/rw_linux_h.pas',
  {$ENDIF}
  {$IFDEF DARWIN}
  sys_mac   in 'sys/mac/sys_mac.pas',
  vid_macos in 'sys/mac/vid_macos.pas',
  snd_mac   in 'sys/mac/snd_mac.pas',
  in_mac    in 'sys/mac/in_mac.pas',
  q_shmac   in 'sys/mac/q_shmac.pas',
  net_udp   in 'sys/mac/net_udp.pas',
  vid_menu  in 'sys/mac/vid_menu.pas',
  glob      in 'sys/mac/glob.pas',
  rw_mac_h  in 'sys/mac/rw_mac_h.pas',
  MoltenVK  in 'sys/mac/MoltenVK.pas', // Add MoltenVK unit
{$ENDIF}
{ Vulkan API support }
  Vulkan     in 'game/vulkan/vulkan.pas',
  VulkanUtils in 'game/vulkan/vulkanutils.pas',
  VulkanRender in 'game/vulkan/vulkanrender.pas',
  kayte in 'engine/kayte/kayte.pas',
  //kayteparser in ' ../kayte/kayteparser.pas',
  platformAsm in 'game/platformasm.pas',
  launcher in 'launcher.pas',

  { Other units }
  qfiles    in 'game/qcommon/qfiles.pas',
  crc       in 'game/qcommon/crc.pas',
  CPas      in 'game/qcommon/CPas.pas',
  cmd       in 'game/qcommon/Cmd.pas',
  Common    in 'game/qcommon/Common.pas',
  CVar      in 'game/qcommon/CVar.pas',
  Files     in 'game/qcommon/Files.pas',
  CModel    in 'game/qcommon/CModel.pas',
  MD4       in 'game/qcommon/md4.pas',
  PMoveUnit in 'game/qcommon/PMoveUnit.pas',
  net_chan  in 'game/qcommon/net_chan.pas',
  Delphi_cdecl_printf in 'game/qcommon/delphi_cdecl_printf.pas',
  q_shared  in 'game/q_shared.pas',
  m_flash   in 'game/m_flash.pas',
  GameUnit  in 'game/GameUnit.pas',
  cl_main   in 'engine/client/cl_main.pas',
  Client    in 'engine/client/Client.pas',
  ref       in 'engine/client/ref.pas',
  menu      in 'engine/client/menu.pas',
  Sound_h   in 'engine/client/sound_h.pas',
  Console   in 'engine/client/Console.pas',
  cl_scrn   in 'engine/client/cl_scrn.pas',
  vid_h     in 'engine/client/vid_h.pas',
  keys      in 'engine/client/keys.pas',
  snd_loc   in 'engine/client/snd_loc.pas',
  cl_input  in 'engine/client/cl_input.pas',
  cl_cin    in 'engine/client/cl_cin.pas',
  snd_dma   in 'engine/client/snd_dma.pas',
  cl_ents   in 'engine/client/cl_ents.pas',
  cl_pred   in 'engine/client/cl_pred.pas',
  cl_view   in 'engine/client/cl_view.pas',
  cl_parse  in 'engine/client/cl_parse.pas',
  Qmenu     in 'engine/client/qmenu.pas',
  cl_tent   in 'engine/client/cl_tent.pas',
  cl_fx     in 'engine/client/cl_fx.pas',
  cl_newfx  in 'engine/client/cl_newfx.pas',
  snd_mix   in 'engine/client/snd_mix.pas',
  snd_mem   in 'engine/client/snd_mem.pas',
  cl_inv    in 'engine/client/cl_inv.pas',
  server    in 'game/server/server.pas',
  sv_game   in 'game/server/sv_game.pas',
  sv_init   in 'game/server/sv_init.pas',
  sv_ccmds  in 'game/server/sv_ccmds.pas',
  Sv_main   in 'game/server/sv_main.pas',
  sv_send   in 'game/server/sv_send.pas',
  sv_ents   in 'game/server/sv_ents.pas',
  sv_user   in 'game/server/sv_user.pas',
  sv_world  in 'game/server/sv_world.pas',
  DelphiTypes  in 'game/qcommon/DelphiTypes.pas',
  q_shared_add in 'game/q_shared_add.pas',
  game_add     in 'game/game_add.pas',
  RealmsStats in 'game/server/realmsstats.pas'
  {$IFDEF DARWIN}
  ,input in 'sys/mac/input.pas'
  {$ENDIF}
  ;

{$IFDEF MSWINDOWS}{$R *.res}{$ENDIF}

var
  {$IFNDEF CPUAARCH64}
  Saved8087CW: Word;
  {$ENDIF}
  CommandLine: String;
  i: Integer;
  {$IFDEF DARWIN}
  args: TComArgvArray;
  oldtime, newtime, time: Integer;
  {$ENDIF}
begin
  { Boot-first renderer picker (software / OpenGL 1 / OpenGL 2). Writes its
    choice into baseq2/config.cfg and returns - the platform-specific boot
    below is otherwise untouched. No-op if a renderer/dedicated mode was
    already given on the command line, or if no display is available. }
  Launcher_Run;

  {$IFNDEF CPUAARCH64}
  { Save the current FPU state and then disable FPU exceptions }
  Saved8087CW := Default8087CW;
  Set8087CW($133f);
  {$ENDIF}

  { Build the command line }
  CommandLine := '';
  for i := 1 to ParamCount do
    CommandLine := CommandLine + ' ' + ParamStr(i);
  CommandLine := Trim(CommandLine);

  {$IFDEF MSWINDOWS}
  WinMain_Run;
  {$ELSE}
  {$IFDEF DARWIN}
  SysMac := TSysMac.Create;
  InitVulkan;
  FillChar(args, SizeOf(args), 0);
  args[0] := PChar(ParamStr(0));
  for i := 1 to ParamCount do
    args[i] := PChar(ParamStr(i));
  Qcommon_Init(ParamCount + 1, @args);
  oldtime := Sys_Milliseconds;
  while True do
  begin
    newtime := Sys_Milliseconds;
    time := newtime - oldtime;
    if time > 0 then
    begin
      Qcommon_Frame(time);
      oldtime := newtime;
    end
    else
      Sleep(1); // yield when there's nothing to do; prevents 100% CPU spin
  end;
  {$ELSE}
  Main(ParamCount, PChar(CommandLine));
  {$ENDIF}
  {$ENDIF}

  {$IFNDEF CPUAARCH64}
  { Reset the FPU to the previous state }
  Set8087CW(Saved8087CW);
  {$ENDIF}
end.
