-- Active `use.lua` for `ports/typescript--microsoft` (Node.js/npm package):
-- Exposes node_modules via NODE_PATH and CLI entrypoints on PATH.
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(_, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local mods = util.join(m.prefix, "lib", "node_modules")
        env.NODE_PATH = (env.NODE_PATH and env.NODE_PATH ~= "") and (mods .. sep .. env.NODE_PATH) or mods
        local binDir = (m.binaries and m.binaries[1]) or util.join(m.prefix, "bin")
        env.PATH = (env.PATH and env.PATH ~= "") and (binDir .. sep .. env.PATH) or binDir
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
