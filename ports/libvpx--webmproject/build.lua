-- libvpx 1.15.0 -- gcpkg port definition.
-- VP8/VP9 codec: SIMD configure using the nasm tool port on PATH.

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
        local util = require("gcpkg.util")
        local optionsMod = ctx.use("plugins/recipe").options
        local opt = ctx.options or {}
        local linkage = ctx.linkage and ctx.linkage() or "static"
        local bt = ctx.build_type and ctx.build_type() or nil
        local j = tostring(ctx.jobs or 4)
        local baseFlags = {
            "--prefix=" .. ctx.prefix,
            "--target=" .. tostring(ctx.option("target", "x86_64-linux-gcc")),
            "--as=" .. tostring(ctx.option("as", "nasm")),
            "--enable-pic",
        }
        if linkage == "shared" then
            baseFlags[#baseFlags + 1] = "--enable-shared"
            baseFlags[#baseFlags + 1] = "--disable-static"
        elseif linkage == "both" then
            baseFlags[#baseFlags + 1] = "--enable-shared"
            baseFlags[#baseFlags + 1] = "--enable-static"
        else
            baseFlags[#baseFlags + 1] = "--enable-static"
            baseFlags[#baseFlags + 1] = "--disable-shared"
        end
        if bt and tostring(bt):lower() == "debug" then
            baseFlags[#baseFlags + 1] = "--enable-debug"
        end
        local cfg = util.concat({ "./configure" }, optionsMod.dedup_configure_args(ctx.all_args(baseFlags)))
        ctx.exec(cfg, { cwd = ctx.src, log = ctx.log })
        local vars = util.merge((ctx.manifest_options or {}).vars or {}, opt.vars or {})
        local makeVars = {}
        for _, k in ipairs(util.keys(vars)) do makeVars[#makeVars + 1] = k .. "=" .. tostring(vars[k]) end
        ctx.exec(util.concat({ "make", "-j" .. j }, makeVars, opt.targets or {}), { cwd = ctx.src, log = ctx.log })
        ctx.exec(util.concat({ "make", opt.install_target or "install" }, makeVars), { cwd = ctx.src, log = ctx.log })
        return {
            includes = { ctx.prefix .. "/include" },
            libdirs  = { ctx.prefix .. "/lib" },
            libs     = { "vpx" },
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
