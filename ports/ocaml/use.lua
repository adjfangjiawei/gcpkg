-- Active `use.lua` for `ports/ocaml`: exposes ocamlc, ocamlopt, and dune binary paths.
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        if m.binaries and #m.binaries > 0 then
            local sep = util.path_sep()
            local binDir = util.join(m.prefix, "bin")
            env.PATH = (env.PATH and env.PATH ~= "") and (binDir .. sep .. env.PATH) or binDir
            if ctx and type(ctx.tools) == "table" then
                ctx.tools.ocamlc = util.join(binDir, "ocamlc")
                ctx.tools.dune = util.join(binDir, "dune")
            end
        end
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
