-- Active `use.lua` for `ports/icu-data` (Boundary #73): exports relocatable ICU_DATA directory.
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(_, env, m)
        if not m or not m.prefix then return end
        env.ICU_DATA = util.join(m.prefix, m.icu_data_dir or util.join("share", "icu"))
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
