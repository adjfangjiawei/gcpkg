-- x264 snapshot-0480cb05 -- gcpkg port definition.
-- Static x264 snapshot for FFmpeg; CLI and external input libraries disabled.
-- License files are installed under share/doc/x264 by gcpkg.port_helpers.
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
        local helpers = ctx.use("plugins/recipe").helpers
        local _spec = (function()
return {
    build = function(ctx)
        local optionsMod = ctx.use("plugins/recipe").options
        local opt = ctx.options or {}
        local mo = ctx.manifest_options or {}
        local linkage = ctx.linkage and ctx.linkage() or "static"
        local cflags, ldflags = helpers.flags(ctx)
        local baseFlags = {
            "--prefix=" .. ctx.prefix,
            "--libdir=" .. util.join(ctx.prefix, "lib"),
            "--includedir=" .. util.join(ctx.prefix, "include"),
            "--extra-cflags=" .. cflags, "--extra-ldflags=" .. ldflags,
        }
        if linkage == "shared" then
            baseFlags[#baseFlags + 1] = "--enable-shared"
        elseif linkage == "both" then
            baseFlags[#baseFlags + 1] = "--enable-static"
            baseFlags[#baseFlags + 1] = "--enable-shared"
        else
            baseFlags[#baseFlags + 1] = "--enable-static"
        end
        local cfg = util.concat({ util.join(ctx.src, "configure") },
                                optionsMod.dedup_configure_args(ctx.all_args(baseFlags)))
        ctx.exec(cfg, { cwd = ctx.src, log = ctx.log })
        local j = tostring(ctx.jobs or 4)
        local vars = util.merge({ CC = ctx.compiler.wrapper_cc }, mo.vars or {}, opt.vars or {})
        local makeVars = {}
        for _, k in ipairs(util.keys(vars)) do makeVars[#makeVars + 1] = k .. "=" .. tostring(vars[k]) end
        ctx.exec(util.concat({ "make", "-j" .. j }, makeVars, opt.targets or {}),
                 { cwd = ctx.src, log = ctx.log })
        ctx.exec(util.concat({ "make", opt.install_target or "install" }, makeVars),
                 { cwd = ctx.src, log = ctx.log })
        if opt.skip_post_install ~= true then
            helpers.license(ctx, { "COPYING" })
        end
        return {
            includes = { util.join(ctx.prefix, "include") },
            libdirs = { util.join(ctx.prefix, "lib") },
            libs = { "x264" },
            binaries = {},
            link_flags = { "-lpthread", "-lm", "-ldl" },
            compdb_files = {},
        }
    end,
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
