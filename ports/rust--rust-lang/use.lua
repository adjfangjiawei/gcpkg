-- Active `use.lua` for `ports/rust--rust-lang`: exposes rustc & cargo tools and isolated CARGO_HOME inside build_dir.
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local binDir = util.join(m.prefix, "bin")
        if m.binaries and #m.binaries > 0 then
            env.PATH = (env.PATH and env.PATH ~= "") and (binDir .. sep .. env.PATH) or binDir
            local ext = (sep == ";") and ".cmd" or ""
            if ctx and type(ctx.tools) == "table" then
                ctx.tools.rustc = util.join(binDir, "rustc" .. ext)
                ctx.tools.cargo = util.join(binDir, "cargo" .. ext)
            end
        end
        if ctx and ctx.build_dir and not env.CARGO_TARGET_DIR then
            env.CARGO_TARGET_DIR = util.join(ctx.build_dir, "target")
        end
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
