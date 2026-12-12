-- Direct gcpkg build (cc.executable) for backward-cpp-03-cmake-consumer
-- Also supports in this same directory:
--   gcpkg build --system cmake
--   gcpkg build --system meson
--   gcpkg build --system gn
--   gcpkg build --system makefile
--   gcpkg build --cmd "sh build.sh"
local cc = require("gcpkg.build.cc")

return {
    name = "backward-cpp-03-cmake-consumer",
    dependencies = { "backward-cpp--bombela" },
    build = function(ctx)
        local bin = cc.executable {
            cxx = true,
            sources = { "src/main.cpp" },
            output = ctx.build_dir .. "/backward_cpp_03_cmake_consumer",
            outdir = ctx.build_dir .. "/obj",
            includes = ctx.includes,
            libdirs = ctx.libdirs,
            libs = ctx.libs,
            link_flags = ctx.link_flags,
            defines = ctx.defines,
            flags = { "-std=c++17", "-O2" },
            cwd = ctx.project_dir,
            compiler = ctx.compiler and ctx.compiler.cxx or nil,
            record = ctx.record,
            exec = ctx.exec,
            log = ctx.log,
            tag = "backward-cpp-03-cmake-consumer",
        }
        gcpkg.log.step("built " .. bin)
        return {}
    end,
}
