-- Active `use.lua` for `ports/tzdata` (Boundary #73): exports relocatable TZDIR.
local util = require("gcpkg.util")
return {
    activate = function(_, env, m)
        if not m or not m.prefix then return end
        env.TZDIR = util.join(m.prefix, m.tzdir or util.join("share", "zoneinfo"))
    end,
}
