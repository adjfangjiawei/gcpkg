-- Active dual-contract `use.lua` (§9.2: `consume` for dev/build + `activate` for runtime)
local util = require("gcpkg.util")
return {
    consume = function(ctx, env, m)
        if not m or not m.prefix then return end
        local incDir = (type(m.includes) == "table" and m.includes[1]) or util.join(m.prefix, "include")
        util.prepend(env, "CPATH", incDir)
        util.prepend(env, "CMAKE_PREFIX_PATH", m.prefix)
    end,
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        -- Header/interface output requires no runtime path mutation.
    end,
}
