-- Active dual-contract `use.lua` for `ports/icu-data` (§9.2).
local util = require("gcpkg.util")
local function _apply(_, env, m)
        if not m or not m.prefix then return end
        env.ICU_DATA = util.join(m.prefix, m.icu_data_dir or util.join("share", "icu"))
end
return {
    consume = _apply,
    activate = _apply,
}
