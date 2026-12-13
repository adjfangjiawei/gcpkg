-- 7-Zip Archiver (`ports/7zip--ip7zip`) (consumed by `plugins/acquire/7zip-archive`).
-- Strictly ZERO bare host `"make"` fallback and generic OS channel dispatch.
local util = require("gcpkg.util")

local function resolve_make_bin(ctx)
    if ctx.tools and type(ctx.tools.make) == "string" and ctx.tools.make ~= "" then
        return ctx.tools.make
    end
    local gm = ctx.dep("ports/gmake--gnu")
    if gm then
        if type(gm.bin_map) == "table" and (gm.bin_map.make or gm.bin_map.gmake) then
            return gm.bin_map.make or gm.bin_map.gmake
        end
        if gm.prefix then
            for _, n in ipairs({ "make", "gmake", "make.exe" }) do
                local cand = util.join(gm.prefix, "bin", n)
                if ctx.fs.isfile(cand) then return cand end
            end
        end
    end
    error("E_HOST_TOOL_FORBIDDEN: GNU make executable missing from declared dependency ports/gmake--gnu")
end

return {
    build = function(ctx)
        if ctx.mode == "external" then
            local ext = ctx.use("plugins/channels/external")
            return ext.bind_external(ctx, ctx.mode_def and ctx.mode_def.probe or {})
        end
        if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
            local ch = ctx.use(ctx.mode_def.channel.provider)
            return ch.install(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
        end
        local acq = ctx.use("plugins/acquire/source-acquire")
        local src = acq.prepare(ctx.mode_def.source, ctx.src_dir, {
            scope = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end },
            cache_dir = ctx.cache_dir,
            port_dir = ctx.port_dir,
            log = ctx.log,
            offline = ctx.offline,
        })
        local tc = ctx.use("plugins/toolchain/c-toolchain")
        local env = util.merge(ctx.env or {}, tc.build_env(ctx))
        local makeBin = resolve_make_bin(ctx)
        local mkDir = util.join(src, "CPP", "7zip", "Bundles", "Alone2")
        ctx.exec({
            makeBin, "-j" .. tostring(ctx.jobs or 4), "-f", "makefile.gcc",
            "CC=" .. tc.compiler("cc"), "CXX=" .. tc.compiler("cxx"),
        }, { cwd = mkDir, env = env, log = ctx.log })
        local binDir = util.join(ctx.prefix, "bin")
        ctx.fs.mkdirs(binDir)
        local outBin = util.join(mkDir, "_o", "7zz")
        assert(ctx.fs.isfile(outBin), "ports/7zip--ip7zip: build did not produce " .. outBin)
        ctx.fs.copy(outBin, util.join(binDir, "7zz"))
        pcall(ctx.fs.chmod, util.join(binDir, "7zz"), 493)
        if util.path_sep() == ":" then ctx.fs.symlink("7zz", util.join(binDir, "7z")) end
        return { binaries = { binDir } }
    end,
}
