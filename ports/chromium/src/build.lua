-- Pure build procedure for chromium/src (all static metadata lives in features.yaml).
-- Reuses GCPKG_CHROMIUM_SRC if already checked out locally, or fetches via depot-tools `fetch --nohooks chromium`.
local util = require("gcpkg.util")

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        if ctx.mode and ctx.mode ~= "source" and ctx.mode ~= "builtin" then
            if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
                local _ch = ctx.use(ctx.mode_def.channel.provider)
                return (_ch.install or _ch.install_pkg)(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
            elseif ctx.mode == "external" then
                return ctx.use("plugins/channels/external").bind_external(ctx, (ctx.mode_def and ctx.mode_def.probe) or {})
            end
        end
        local fs = ctx.fs
        local _spec = (function()
return {
    build = function(ctx)
        local envSrc = (ctx.env and ctx.env.GCPKG_CHROMIUM_SRC) or ""
        if envSrc ~= "" and fs.isdir(envSrc) then
            fs.mkdirs(ctx.prefix)
            fs.symlink(envSrc, util.join(ctx.prefix, "src"))
            return { includes = { envSrc }, libdirs = {}, libs = {}, binaries = {} }
        end
        local noHistory = ctx.option("no_history", true)
        local cmd = { "fetch", "--nohooks" }
        if noHistory then cmd[#cmd + 1] = "--no-history" end
        cmd[#cmd + 1] = "chromium"
        fs.mkdirs(ctx.prefix)
        ctx.exec(cmd, { cwd = ctx.prefix, log = ctx.log, env = ctx.env })
        return {
            includes = { util.join(ctx.prefix, "src") },
            libdirs = {},
            libs = {},
            binaries = {},
        }
    end,
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
