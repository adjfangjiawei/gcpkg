-- Active `use.lua` for `ports/py-markdown-it-py--executablebooks` (Python package):
-- Prepends installed site-packages to PYTHONPATH and exposes any console scripts on PATH.
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(_, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local sitePkg = util.join(m.prefix, "lib", "python3", "site-packages")
        env.PYTHONPATH = (env.PYTHONPATH and env.PYTHONPATH ~= "") and (sitePkg .. sep .. env.PYTHONPATH) or sitePkg
        if m.binaries and #m.binaries > 0 then
            local binDir = m.binaries[1]
            env.PATH = (env.PATH and env.PATH ~= "") and (binDir .. sep .. env.PATH) or binDir
        end
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
