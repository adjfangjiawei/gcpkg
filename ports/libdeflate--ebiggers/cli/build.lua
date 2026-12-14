-- libdeflate-cli 1.26 -- atomic libdeflate-gzip / libdeflate-gunzip CLI linking libdeflate.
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
        local dep = assert(ctx.dep("libdeflate"), "gcpkg: libdeflate-cli requires libdeflate")
        local cc = ctx.env.CC or "cc"
        local bindir = util.join(ctx.prefix, "bin")
        local cfgdir = util.join(ctx.src, "programs", "_gcpkg_cfg")
        fs.mkdirs(bindir)
        fs.mkdirs(cfgdir)
        fs.write(util.join(cfgdir, "config.h"), [[
#define HAVE_CLOCK_GETTIME 1
#define HAVE_FUTIMENS 1
#define HAVE_POSIX_FADVISE 1
#define HAVE_POSIX_MADVISE 1
#define HAVE_STAT_NANOSECOND_PRECISION 1
]])
        local libdir = util.join(dep.prefix, "lib")
        local out_gzip = util.join(bindir, "libdeflate-gzip")
        ctx.exec({
            cc, "-O2", "-std=c11", "-DHAVE_CONFIG_H", "-D_GNU_SOURCE",
            "-I" .. cfgdir,
            "-I" .. util.join(dep.prefix, "include"),
            "-I" .. ctx.src,
            "-I" .. util.join(ctx.src, "programs"),
            util.join(ctx.src, "programs", "gzip.c"),
            util.join(ctx.src, "programs", "prog_util.c"),
            util.join(ctx.src, "programs", "tgetopt.c"),
            "-L" .. libdir,
            "-Wl,-rpath," .. libdir,
            "-ldeflate",
            "-o", out_gzip,
        }, { cwd = ctx.src, log = ctx.log })
        ctx.exec({ "ln", "-sf", "libdeflate-gzip", util.join(bindir, "libdeflate-gunzip") }, { log = ctx.log })
        return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir } }
    end,
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
