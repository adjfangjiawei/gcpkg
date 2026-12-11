-- lisp/sbcl 2.6.11 -- Steel Bank Common Lisp (SBCL) prebuilt native compiler.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local net = require("gcpkg.net")

return recipe.define {
    name = "lisp/sbcl",
    version = "2.6.11",
    license = "BSD-2-Clause",
    homepage = "https://www.sbcl.org",
    description = "Steel Bank Common Lisp (SBCL) high-performance Common Lisp compiler",
    abi_surface = "tool",
    dependencies = {},
    build = function(ctx)
        local ver = ctx.version or "2.6.11"
        local arch = (ctx.arch == "aarch64" or ctx.arch == "arm64") and "arm64" or "x86-64"
        local url = string.format("https://downloads.sourceforge.net/project/sbcl/sbcl/%s/sbcl-%s-%s-linux-binary.tar.bz2", ver, ver, arch)
        local dst = util.join(ctx.build_dir, "sbcl-bin")
        net.prepare({ url = url, strip = 1 }, dst, {
            cache_dir = util.join(ctx.store.root, "cache"),
            log = ctx.log,
        })
        fs.mkdirs(ctx.prefix)
        ctx.exec({ "sh", "install.sh" }, {
            cwd = dst,
            log = ctx.log,
            env = util.merge(ctx.env or {}, { INSTALL_ROOT = ctx.prefix }),
        })
        return {
            includes = {},
            libdirs = { util.join(ctx.prefix, "lib") },
            libs = {},
            binaries = { util.join(ctx.prefix, "bin") },
        }
    end,
    exports = {
        libdirs = { "@LIBDIR@" },
        binaries = { "@PREFIX@/bin" },
    },
}
