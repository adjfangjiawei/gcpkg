-- 7-Zip Archiver umbrella (`ports/7zip--ip7zip`, Redline 6 / §7.3).
-- Stage-0 external / OS channels or Stage-2 zero-rebuild forwarding of atomic `ports/7zip--ip7zip/cli`
-- (ZERO upstream `Bundles/Alone2/makefile.gcc`, ZERO vendored `Blake2s.c`/`Xxh64.c`).
local util = require("gcpkg.util")

return {
    resolve_inputs = function(ctx)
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

        local cliDep = assert(ctx.dep("ports/7zip--ip7zip/cli"), "ports/7zip--ip7zip: missing ports/7zip--ip7zip/cli")
        local fs = ctx.fs
        local binDir = util.join(ctx.prefix, "bin")
        fs.mkdirs(binDir)
        local depBin = (type(cliDep.binaries) == "table" and cliDep.binaries[1]) or util.join(cliDep.prefix, "bin")
        local ext = (util.path_sep() == ";") and ".exe" or ""
        local binMap = {}
        for _, name in ipairs({ "7zz", "7z" }) do
            local fname = name .. ext
            local srcF = util.join(depBin, fname)
            if fs.isfile(srcF) then
                local dstF = util.join(binDir, fname)
                if util.path_sep() == ":" and cliDep.key then
                    fs.symlink("../../" .. cliDep.key .. "/bin/" .. fname, dstF)
                else
                    fs.copy(srcF, dstF)
                    pcall(fs.chmod, dstF, 493)
                end
                binMap[name] = dstF
            end
        end
        assert(binMap["7zz"] or binMap["7z"], "ports/7zip--ip7zip: cli dependency produced no 7zz/7z binary")
        return {
            binaries = { binDir },
            bin_map = binMap,
            exports_link_artifacts = false,
        }
    end,
}
