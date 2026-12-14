-- gsl-cli 2.8 -- atomic GSL CLI tools (gsl-histogram, gsl-randist) linked against libgsl.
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
        local libgsl = assert(ctx.dep("gsl--gnu/lib"), "gcpkg: gsl-cli requires libgsl")
        local inc = util.join(libgsl.prefix, "include")
        local libdir = util.join(libgsl.prefix, "lib")
        local cc = ctx.env.CC or "cc"
        local bindir = util.join(ctx.prefix, "bin")
        fs.mkdirs(bindir)
        local cfgDir = util.join(ctx.src, "_gcpkg_cfg")
        fs.mkdirs(cfgDir)
        fs.write(util.join(cfgDir, "config.h"), '#define VERSION "2.8"\n#define HAVE_DECL_ISFINITE 1\n')
        for _, name in ipairs({ "gsl-histogram", "gsl-randist" }) do
            ctx.exec({
                cc, "-O2",
                "-I" .. cfgDir,
                "-I" .. inc,
                util.join(ctx.src, name .. ".c"),
                "-L" .. libdir,
                "-Wl,-rpath," .. libdir,
                "-lgsl", "-lgslcblas", "-lm",
                "-o", util.join(bindir, name),
            }, { cwd = ctx.src, log = ctx.log })
        end
        return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir } }
    end,
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
