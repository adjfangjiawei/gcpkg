-- Zig Toolchain Software Port (`ports/zig--ziglang`) (Boundary #8 & #46).
-- Pure Lua install (`ctx.fs.copy_tree` + `ctx.fs.symlink` — ZERO bare `cp`/`ln`!).
local util = require("gcpkg.util")
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        if ctx.mode == "external" then
            local ext = ctx.use("plugins/channels/external")
            return ext.bind_external(ctx, ctx.mode_def and ctx.mode_def.probe or {})
        end
        local fs = ctx.fs
        local acq = ctx.use("plugins/acquire/source-acquire")
        local srcDir = acq.prepare(ctx.mode_def.source, ctx.src_dir, {
            scope = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end },
            cache_dir = ctx.cache_dir,
            port_dir = ctx.port_dir,
            log = ctx.log,
        })
        fs.copy_tree(srcDir, ctx.prefix)
        local binDir = util.join(ctx.prefix, "bin")
        fs.mkdirs(binDir)
        local exeName = (util.path_sep() == ";") and "zig.exe" or "zig"
        local rootExe = util.join(ctx.prefix, exeName)
        local binExe = util.join(binDir, exeName)
        if fs.isfile(rootExe) and not fs.exists(binExe) then
            if util.path_sep() == ":" then
                fs.symlink("../zig", binExe)
            else
                fs.write(util.join(binDir, "zig.cmd"), "@echo off\r\n\"%~dp0..\\zig.exe\" %*\r\n")
            end
        end
        return { binaries = { binDir } }
    end,
}
