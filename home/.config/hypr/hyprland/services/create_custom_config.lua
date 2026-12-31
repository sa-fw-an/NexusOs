require("hyprland/lib")

-- your own files, if one of them is missing
hl.on("hyprland.start", function()
   if (HOME or "") == "" then return end
   for _, name in ipairs({ "env", "execs", "general", "keybinds", "rules", "variables" }) do
      create_if_not_exists(HOME .. "/.config/hypr/custom/" .. name .. ".lua")
   end
end)
