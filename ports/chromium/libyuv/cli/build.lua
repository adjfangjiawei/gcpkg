-- Pure build procedure for chromium/libyuv/cli (all static metadata lives in features.yaml).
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
        local atomic = ctx.use("plugins/recipe").atomic
        local _spec = (function()
return {
    build = function(ctx)
        local dep = assert(atomic.find_dep(ctx, "chromium/libyuv") or ctx.dep("libyuv"),
            "gcpkg: chromium/libyuv/cli requires chromium/libyuv")
        local cxx = (ctx.compiler and ctx.compiler.cxx) or (ctx.env and ctx.env.CXX) or "clang++"
        local bindir = util.join(ctx.prefix, "bin")
        fs.mkdirs(bindir)
        local libdir = util.join(dep.prefix, "lib")
        local depKey = util.basename(dep.prefix)
        ctx.exec({
            cxx, "-std=c++17", "-O2", "-fuse-ld=lld",
            "-I" .. util.join(dep.prefix, "include"),
            util.join(ctx.src, "util", "yuvconvert.cc"),
            "-L" .. libdir,
            "-Wl,-rpath,$ORIGIN/../lib",
            "-Wl,-rpath,$ORIGIN/../../" .. depKey .. "/lib",
            "-lyuv", "-lm",
            "-o", util.join(bindir, "yuvconvert"),
        }, { cwd = ctx.src, log = ctx.log, env = ctx.env })
        return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir } }
    end,
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
