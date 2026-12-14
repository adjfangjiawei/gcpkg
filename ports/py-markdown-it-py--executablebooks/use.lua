-- Active dual-contract `use.lua` for `ports/py-markdown-it-py--executablebooks` (Python package).
local util = require("gcpkg.util")
local function prepend(env, key, val)
    if not val or val == "" then return end
    local sep = util.path_sep()
    env[key] = (env[key] and env[key] ~= "") and (val .. sep .. env[key]) or val
end
local function apply_python(env, m)
    prepend(env, "PYTHONPATH", util.join(m.prefix, "lib", "python3", "site-packages"))
    if m.binaries and #m.binaries > 0 then
        prepend(env, "PATH", m.binaries[1])
    end
end
return {
    consume = function(_ctx, env, m)
        if not m or not m.prefix then return end
        apply_python(env, m)
    end,
    activate = function(_ctx, env, m)
        if not m or not m.prefix then return end
        apply_python(env, m)
    end,
}
