-- pkgconf Umbrella (`ports/pkgconf`) (Boundaries #32, #47, #48).
-- Zero-rebuild umbrella over atomic `ports/pkgconf/libpkgconf` + `ports/pkgconf/cli` (or external Stage-0).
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
        local cli = ctx.dep("ports/pkgconf/cli")
        local binDir = util.join(ctx.prefix, "bin")
        local hasBin = false
        if cli and cli.prefix and ctx.fs.isdir(util.join(cli.prefix, "bin")) then
            ctx.fs.mkdirs(binDir)
            for _, name in ipairs(ctx.fs.listdir(util.join(cli.prefix, "bin")) or {}) do
                local src = util.join(cli.prefix, "bin", name)
                local dst = util.join(binDir, name)
                if ctx.fs.isfile(src) and not ctx.fs.exists(dst) then
                    ctx.fs.symlink(src, dst)
                    hasBin = true
                end
            end
        end
        return { meta = true, binaries = hasBin and { binDir } or {} }
    end,
}
