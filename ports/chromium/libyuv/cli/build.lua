-- libyuv-cli 1899 -- atomic yuvconvert CLI utility linking libyuv.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "chromium/libyuv/cli",
    version = "1899",
    license = "BSD-3-Clause",
    homepage = "https://chromium.googlesource.com/libyuv/libyuv/",
    description = "Atomic libyuv CLI conversion tool (yuvconvert) linking libyuv",
    source = { git = "https://chromium.googlesource.com/libyuv/libyuv", ref = "main" },
    dependencies = { "chromium/libyuv" },
    build = function(ctx)
        local dep = assert(ctx.dep("libyuv"), "gcpkg: libyuv-cli requires libyuv")
        local cxx = ctx.env.CXX or "c++"
        local bindir = util.join(ctx.prefix, "bin")
        fs.mkdirs(bindir)
        local libdir = util.join(dep.prefix, "lib")
        ctx.exec({
            cxx, "-std=c++17", "-O2",
            "-I" .. util.join(dep.prefix, "include"),
            util.join(ctx.src, "util", "yuvconvert.cc"),
            "-L" .. libdir,
            "-Wl,-rpath," .. libdir,
            "-lyuv", "-lm",
            "-o", util.join(bindir, "yuvconvert"),
        }, { cwd = ctx.src, log = ctx.log })
        return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir } }
    end,
}
