-- quickjs-cli 2025-04-26 -- atomic QuickJS CLI tools (qjs, qjsc) linking libquickjs.
-- Compatible upstream range: QuickJS 2024..2025 releases (qjs.c, qjsc.c, repl.js).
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
        local atomic = ctx.use("plugins/recipe").atomic
        local fs = ctx.fs
        local cc = (ctx.has and ctx.has("plugins/systems/cc")) and ctx.use("plugins/systems/cc") or nil
        local _spec = (function()
return {
    build = function(ctx)
        local bindir = util.join(ctx.prefix, "bin")
        fs.mkdirs(bindir)
        fs.mkdirs(ctx.build_dir)

        local ver = (fs.read(util.join(ctx.src, "VERSION")) or ctx.version):gsub("%s+$", "")
        local deps = atomic.collect_dep_flags(ctx)
        local incs = util.concat({ ctx.src }, deps.includes)
        local qjsPrefix = ctx.prefix
        for _, dep in ipairs(ctx.all_dependencies or {}) do
            if dep.name == "quickjs--bellard/libquickjs" and dep.prefix then qjsPrefix = dep.prefix end
        end

        local commonDefines = { "_GNU_SOURCE", 'CONFIG_VERSION="' .. ver .. '"' }
        local commonFlags = { "-O2", "-fwrapv", "-funsigned-char", "-Wno-sign-compare", "-Wno-unused-parameter" }

        local qjscObjs = cc.compile {
            sources = { util.join(ctx.src, "qjsc.c") },
            includes = incs,
            defines = util.concat(commonDefines, { 'CONFIG_CC="clang"', 'CONFIG_PREFIX="' .. qjsPrefix .. '"' }),
            flags = commonFlags,
            cwd = ctx.src,
            outdir = util.join(ctx.build_dir, "obj_qjsc"),
            compiler = ctx.compiler.wrapper_cc,
            exec = ctx.exec, record = ctx.record, log = ctx.log,
            tag = "quickjs-cli",
        }
        local qjscExe = util.join(bindir, "qjsc")
        cc.link {
            objects = qjscObjs, output = qjscExe,
            compiler = ctx.compiler.wrapper_cc, flags = deps.flat_link_flags,
            cwd = ctx.build_dir, exec = ctx.exec, log = ctx.log,
        }

        local replC = util.join(ctx.build_dir, "repl.c")
        ctx.exec({ qjscExe, "-s", "-c", "-o", replC, "-m", util.join(ctx.src, "repl.js") },
                 { cwd = ctx.src, log = ctx.log, env = ctx.env })

        local qjsObjs = cc.compile {
            sources = { util.join(ctx.src, "qjs.c"), replC },
            includes = incs,
            defines = commonDefines,
            flags = commonFlags,
            cwd = ctx.src,
            outdir = util.join(ctx.build_dir, "obj_qjs"),
            compiler = ctx.compiler.wrapper_cc,
            exec = ctx.exec, record = ctx.record, log = ctx.log,
            tag = "quickjs-cli",
        }
        cc.link {
            objects = qjsObjs, output = util.join(bindir, "qjs"),
            compiler = ctx.compiler.wrapper_cc, flags = util.concat({ "-rdynamic" }, deps.flat_link_flags),
            cwd = ctx.build_dir, exec = ctx.exec, log = ctx.log,
        }

        return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir } }
    end,
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
