-- libbase64-cli 0.5.2 -- atomic base64 CLI executable linking libbase64.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "libbase64-cli--aklomp",
    version = "0.5.2",
    license = "BSD-2-Clause",
    homepage = "https://github.com/aklomp/base64",
    description = "SIMD-accelerated base64 CLI tool linking atomic libbase64",
    source = {
        url = "https://codeload.github.com/aklomp/base64/tar.gz/refs/tags/v0.5.2",
        sha256 = "723a0f9f4cf44cf79e97bcc315ec8f85e52eb104c8882942c3f2fba95acc080d",
        strip = 1,
    },
    dependencies = { "libbase64--aklomp" },
    build = function(ctx)
        local dep = assert(ctx.dep("libbase64"), "gcpkg: libbase64-cli requires libbase64")
        local cc = ctx.env.CC or "cc"
        local bindir = util.join(ctx.prefix, "bin")
        fs.mkdirs(bindir)
        local libdir = util.join(dep.prefix, "lib")
        ctx.exec({
            cc, "-O2",
            "-I" .. util.join(dep.prefix, "include"),
            util.join(ctx.src, "bin", "base64.c"),
            "-L" .. libdir,
            "-Wl,-rpath," .. libdir,
            "-lbase64",
            "-o", util.join(bindir, "base64"),
        }, { cwd = ctx.src, log = ctx.log })
        return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir } }
    end,
}
