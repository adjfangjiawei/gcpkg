-- Umbrella composition for `ports/openocd` (Boundary #77, Redline 6 / §7.3).
-- Stage-0 external / OS channels or Stage-2 zero-rebuild forwarding of atomic `ports/openocd/cli`.
local util = require("gcpkg.util")

return {
    resolve_inputs = function(_)
        return nil
    end,

    build = function(ctx)
        if ctx.mode == "external" then
            local ext = ctx.use("plugins/channels/external")
            return ext.bind_external(ctx, ctx.mode_def and ctx.mode_def.probe or {})
        end
        if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
            local ch = ctx.use(ctx.mode_def.channel.provider)
            return ch.install(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
        end

        local cliDep = assert(ctx.dep("ports/openocd/cli"), "ports/openocd: missing ports/openocd/cli")
        local fs = ctx.fs
        local isWin = (util.path_sep() == ";")
        local ext = isWin and ".exe" or ""
        local binDir = util.join(ctx.prefix, "bin")
        fs.mkdirs(binDir)

        local srcBin = util.join(cliDep.prefix, "bin", "openocd" .. ext)
        assert(fs.isfile(srcBin), "ports/openocd: cli dependency produced no openocd binary")
        local dstBin = util.join(binDir, "openocd" .. ext)
        if not isWin and cliDep.key then
            fs.symlink("../../" .. cliDep.key .. "/bin/openocd" .. ext, dstBin)
        else
            fs.copy(srcBin, dstBin)
            pcall(fs.chmod, dstBin, 493)
        end

        local cliScripts = util.join(cliDep.prefix, "share", "openocd", "scripts")
        if fs.isdir(cliScripts) then
            fs.copy_tree(cliScripts, util.join(ctx.prefix, "share", "openocd", "scripts"))
        end

        return {
            binaries = { binDir },
            bin_map = { openocd = dstBin },
            exports_link_artifacts = false,
        }
    end,
}
