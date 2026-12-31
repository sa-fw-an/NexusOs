HOME = os.getenv("HOME")

function is_file_exists(name)
   local f = io.open(name, "r")
   if f ~= nil then
      io.close(f)
      return true
   else
      return false
   end
end

-- The keyboard layout this computer was set up with: the login screen already uses it, and a password with
-- special characters cannot be typed on the lock screen with another one. Settings > Keyboard overrides it.
function system_keyboard()
   local found = {}
   for _, name in ipairs({ "/etc/vconsole.conf", "/etc/default/keyboard" }) do
      local f = io.open(name, "r")
      if f then
         for line in f:lines() do
            local key, value = line:match('^%s*([A-Z]+)%s*=%s*["\']?([%w%-_,.]*)')
            if key and value ~= "" and not found[key] then found[key] = value end
         end
         f:close()
      end
      if found.XKBLAYOUT then break end -- the variant of the other file belongs to another layout
   end
   if found.XKBLAYOUT then return found.XKBLAYOUT, found.XKBVARIANT or "" end
   -- only a console keymap ("de-latin1", "uk"): systemd has a list of what each one is on a desktop
   local f = found.KEYMAP and io.open("/usr/share/systemd/kbd-model-map", "r")
   if f then
      for line in f:lines() do
         local keymap, layout, variant = line:match("^(%S+)%s+(%S+)%s+%S+%s+(%S+)")
         if keymap == found.KEYMAP then f:close() return layout, variant == "-" and "" or variant end
      end
      f:close()
   end
   -- not in the list: its first part is the layout name for most countries
   local map = (found.KEYMAP or ""):match("^(%l%l)%f[%L]")
   map = ({ uk = "gb", la = "latam", sv = "se", cf = "ca", sg = "ch" })[map] or map
   if map and is_file_exists("/usr/share/X11/xkb/symbols/" .. map) then return map, "" end
   return "us", ""
end

function create_if_not_exists(path)
   if not is_file_exists(path) then
      os.execute("mkdir -p \"$(dirname \"" .. path .. "\")\"")
      os.execute("echo '-- NexusOS updates do not overwrite this file.\n-- The file name is for the sake of organization and does not matter\n-- See the corresponding files in ~/.config/hypr/hyprland for examples' > \"" .. path .. "\"")
      return true
   end
   return false
end

-- is this program there? Ollama's own installer uses /usr/local/bin, snaps have /snap/bin
function installed(app)
    for dir in (os.getenv("PATH") or "/usr/local/bin:/usr/bin"):gmatch("[^:]+") do
        if is_file_exists(dir .. "/" .. app) then return true end
    end
    return false
end
