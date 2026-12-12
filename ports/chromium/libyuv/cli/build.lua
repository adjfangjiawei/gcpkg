-- Pure build procedure for chromium/libyuv/cli (all static metadata lives in features.yaml).
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local atomic = require("gcpkg.atomic")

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
