-- Direct gcpkg build (cc.executable) for concurrentqueue-01-mpmc-lockfree-queue
-- Also supports in this same directory:
--   gcpkg build --system cmake
--   gcpkg build --system meson
--   gcpkg build --system gn
--   gcpkg build --system makefile
--   gcpkg build --cmd "sh build.sh"
local util = require("gcpkg.util")

return {
    name = "concurrentqueue-01-mpmc-lockfree-queue",
    dependencies = { "concurrentqueue--cameron314" },
    build = function(ctx)
        local cc = ctx.use("plugins/systems/cc")
        local bin = cc.executable {
            cxx = true,
            sources = { "src/main.cpp" },
            output = ctx.build_dir .. "/concurrentqueue_01_mpmc_lockfree_queue",
            outdir = ctx.build_dir .. "/obj",
            includes = ctx.includes,
            libdirs = ctx.libdirs,
            libs = util.concat(ctx.libs or {}, { "pthread" }),
            link_flags = ctx.link_flags,
            defines = ctx.defines,
            flags = { "-std=c++17", "-O2" },
            cwd = ctx.project_dir,
            compiler = ctx.compiler and ctx.compiler.cxx or nil,
            record = ctx.record,
            exec = ctx.exec,
            log = ctx.log,
            tag = "concurrentqueue-01-mpmc-lockfree-queue",
        }
        gcpkg.log.step("built " .. bin)
        return {}
    end,
}
