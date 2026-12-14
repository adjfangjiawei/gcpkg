-- Active dual-contract `use.lua` for `sys-ports/amdgpu-driver` (Host Kernel Boundary runtime contract).
local util = require("gcpkg.util")
local function prepend(env, key, val)
    if not val or val == "" then return end
    local sep = util.path_sep()
    env[key] = (env[key] and env[key] ~= "") and (val .. sep .. env[key]) or val
end
return {
    consume = function(_ctx, env, m)
        if not m or not m.prefix then return end
        local libDir = (type(m.libdirs) == "table" and m.libdirs[1]) or util.join(m.prefix, "lib")
        prepend(env, "LIBRARY_PATH", libDir)
    end,
    activate = function(_ctx, env, m)
        if not m or not m.prefix then return end
        local libDir = (type(m.libdirs) == "table" and m.libdirs[1]) or util.join(m.prefix, "lib")
        prepend(env, "LD_LIBRARY_PATH", libDir)
        if m.extra and m.extra.hsa_override_gfx_version then
            env.HSA_OVERRIDE_GFX_VERSION = tostring(m.extra.hsa_override_gfx_version)
        end
    end,
}
