-- Android SDK Platform-Tools (`ports/android-platform-tools`) (Boundary #68).
local util = require("gcpkg.util")
return {
    resolve_inputs = function(ctx)
        if ctx.mode ~= "binary" then return nil end
        return ctx.use("plugins/recipe").resolve_inputs(ctx)
    end,
    build = function(ctx)
        if ctx.mode == "external" then
            local ext = ctx.use("plugins/channels/external")
            return ext.bind_external(ctx, ctx.mode_def and ctx.mode_def.probe or {})
        elseif ctx.mode == "apt" then
            local ch = ctx.use("plugins/channels/apt")
            return ch.install(ctx, ctx.mode_def and ctx.mode_def.channel or {}, {
                version_range = ctx.doc and ctx.doc.version_range,
            })
        end
        local acq = ctx.use("plugins/acquire/source-acquire")
        local binDir = util.join(ctx.prefix, "bin")
        ctx.fs.mkdirs(binDir)
        local extracted = acq.prepare(ctx.mode_def.source, ctx.src_dir, {
            scope = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end },
            cache_dir = ctx.cache_dir,
            port_dir = ctx.port_dir,
            log = ctx.log,
        })
        local binMap = {}
        for _, name in ipairs({ "adb", "fastboot", "mke2fs", "make_f2fs", "sload_f2fs", "etc1tool", "hprof-conv", "sqlite3" }) do
            local src = util.join(extracted, name)
            if ctx.fs.isfile(src) then
                local dst = util.join(binDir, name)
                ctx.fs.copy(src, dst)
                pcall(ctx.fs.chmod, dst, 493)
                binMap[name] = dst
            end
        end
        assert(binMap.adb, "ports/android-platform-tools: adb binary missing from archive")
        return { binaries = { binDir }, bin_map = binMap, exports_link_artifacts = false }
    end,
}
