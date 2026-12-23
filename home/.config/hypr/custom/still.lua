-- run fn with the pointer left where it is: Hyprland moves it to the middle of whatever gets the focus
return function(fn)
    local nw = hl.get_config("cursor.no_warps")
    hl.config({ cursor = { no_warps = true } })
    local ok, res = pcall(fn)
    hl.config({ cursor = { no_warps = nw == true or nw == 1 } })
    if not ok then error(res, 0) end
    return res
end
