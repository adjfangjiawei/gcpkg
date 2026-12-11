-- pocketpy-cli 2.2.0 -- atomic PocketPy command-line interpreter linking libpocketpy.
-- Compatible upstream range: PocketPy 2.x (src2/main.c entrypoint).
local atomic = require("gcpkg.atomic")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local cc = require("gcpkg.build.cc")

return {
    name = "pocketpy-cli--pocketpy",
    version = "2.2.0",
    license = "MIT",
    homepage = "https://pocketpy.dev",
    description = "PocketPy standalone CLI interpreter binary (links atomic libpocketpy)",
    source = {
        url = "https://codeload.github.com/pocketpy/pocketpy/tar.gz/refs/tags/v2.2.0",
        strip = 1,
    },
    dependencies = { "libpocketpy--pocketpy" },
    build = function(ctx)
        atomic.check_version_range("pocketpy-cli", ctx.version, "2.0.0", "2.99.99")
        local bindir = util.join(ctx.prefix, "bin")
        fs.mkdirs(bindir)
        fs.mkdirs(ctx.build_dir)

        local deps = atomic.collect_dep_flags(ctx)
        local objs = cc.compile {
            sources = { util.join(ctx.src, "src2", "main.c") },
            includes = deps.includes,
            defines = { "NDEBUG" },
            flags = { "-std=c11", "-O2" },
            cwd = ctx.src,
            outdir = util.join(ctx.build_dir, "obj"),
            compiler = ctx.compiler.wrapper_cc,
            exec = ctx.exec, record = ctx.record, log = ctx.log,
            tag = "pocketpy-cli",
        }
        cc.link {
            objects = objs,
            output = util.join(bindir, "pocketpy"),
            compiler = ctx.compiler.wrapper_cc,
            flags = deps.flat_link_flags,
            cwd = ctx.build_dir,
            exec = ctx.exec, log = ctx.log,
        }
        return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir } }
    end,
}
