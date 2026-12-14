-- Active `use.lua` for L0 config atom `ports/pcre2--pcre2project/config`.
local util = require("gcpkg.util")
return {
    consume = function(_ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local function prepend(k, v)
            if not v or v == "" then return end
            env[k] = (env[k] and env[k] ~= "") and (v .. sep .. env[k]) or v
        end
        local incDir = (type(m.includes) == "table" and m.includes[1]) or util.join(m.prefix, "include")
        prepend("CPATH", incDir)
        prepend("PKG_CONFIG_PATH", util.join(m.prefix, "lib", "pkgconfig"))
        prepend("CMAKE_PREFIX_PATH", m.prefix)
    end,
    activate = function() end,
}
