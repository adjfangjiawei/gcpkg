-- Active dual-contract `use.lua` for `ports/tzdata` (§9.2).
local util = require("gcpkg.util")
local function _apply(_, env, m)
        if not m or not m.prefix then return end
        env.TZDIR = util.join(m.prefix, m.tzdir or util.join("share", "zoneinfo"))
end
return {
    consume = _apply,
    activate = _apply,
}
