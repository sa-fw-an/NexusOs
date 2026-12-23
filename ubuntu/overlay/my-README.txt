This folder is yours. Installing, updating and uninstalling NexusOS never change the files you create here.

  hyprland.lua   read last by Hyprland: monitors, keys, window rules, programs to start
  kitty.conf     read last by the kitty terminal
  config.fish    read last by the fish shell

Example hyprland.lua:
  hl.bind("SUPER + B", hl.dsp.exec_cmd("firefox"))
  hl.on("hyprland.start", function() hl.exec_cmd("nm-applet") end)

Everything you change in the Settings app is stored in ~/.config/nexusos/config.json; updates keep that too.
