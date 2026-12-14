-- Direct gcpkg build (cc.executable) for backward-cpp-01-stacktrace-print
-- Also supports in this same directory:
--   gcpkg build --system cmake
--   gcpkg build --system meson
--   gcpkg build --system gn
--   gcpkg build --system makefile
--   gcpkg build --cmd "sh build.sh"
local util = require("gcpkg.util")

return {
    name = "backward-cpp-01-stacktrace-print",
    dependencies = { "backward-cpp--bombela" },
    build = function(ctx)
        local cc = ctx.use("plugins/systems/cc")
        local bin = cc.executable {
            cxx = true,
            sources = { "src/main.cpp" },
            output = ctx.build_dir .. "/backward_cpp_01_stacktrace_print",
            outdir = ctx.build_dir .. "/obj",
            includes = ctx.includes,
            libdirs = ctx.libdirs,
            libs = util.concat(ctx.libs or {}, { "dl" }),
            link_flags = ctx.link_flags,
            defines = ctx.defines,
            flags = { "-std=c++17", "-O2" },
            cwd = ctx.project_dir,
            compiler = ctx.compiler and ctx.compiler.cxx or nil,
            record = ctx.record,
            exec = ctx.exec,
            log = ctx.log,
            tag = "backward-cpp-01-stacktrace-print",
        }
        gcpkg.log.step("built " .. bin)
        return {}
    end,
}
