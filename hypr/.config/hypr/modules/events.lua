-- ~/.config/hypr/modules/events.lua

-- Autostart

-- See https://wiki.hypr.land/Configuring/Basics/Autostart/

hl.on("hyprland.start", function () 
  hl.exec_cmd("awww-daemon")
  hl.exec_cmd("qs -c home -n -d")
  hl.exec_cmd("fcitx5")
  hl.exec_cmd("protonvpn-app")
end)

-- See https://wiki.hypr.land/Configuring/Advanced-and-Cool/Permissions/

-- hl.config({
--   ecosystem = {
--     enforce_permissions = true,
--   },
-- })

-- hl.permission("/usr/(bin|local/bin)/grim", "screencopy", "allow")
-- hl.permission("/usr/(lib|libexec|lib64)/xdg-desktop-portal-hyprland", "screencopy", "allow")
-- hl.permission("/usr/(bin|local/bin)/hyprpm", "plugin", "allow")

