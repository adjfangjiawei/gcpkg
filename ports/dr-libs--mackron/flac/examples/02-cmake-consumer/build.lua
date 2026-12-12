-- Direct gcpkg build (cc.executable) for dr-libs-flac-02-cmake-consumer
-- Also supports in this same directory:
--   gcpkg build --system cmake
--   gcpkg build --system meson
--   gcpkg build --system gn
--   gcpkg build --system makefile
--   gcpkg build --cmd "sh build.sh"
local cc = require("gcpkg.build.cc")

return {
    name = "dr-libs-flac-02-cmake-consumer",
    dependencies = { "dr-libs--mackron/flac", "dr-flac" },
    build = function(ctx)
        local bin = cc.executable {
            cxx = false,
            sources = { "src/main.c" },
            output = ctx.build_dir .. "/dr_libs_flac_02_cmake_consumer",
            outdir = ctx.build_dir .. "/obj",
            includes = ctx.includes,
            libdirs = ctx.libdirs,
            libs = ctx.libs,
            link_flags = ctx.link_flags,
            defines = ctx.defines,
            flags = { "-std=c11", "-O2" },
            cwd = ctx.project_dir,
            compiler = ctx.compiler and ctx.compiler.cc or nil,
            record = ctx.record,
            exec = ctx.exec,
            log = ctx.log,
            tag = "dr-libs-flac-02-cmake-consumer",
        }
        gcpkg.log.step("built " .. bin)
        return {}
    end,
}
