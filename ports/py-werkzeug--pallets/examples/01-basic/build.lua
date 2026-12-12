-- Direct gcpkg build (cc.executable) for py-werkzeug-01-basic
-- Also supports in this same directory:
--   gcpkg build --system cmake
--   gcpkg build --system meson
--   gcpkg build --system gn
--   gcpkg build --system makefile
--   gcpkg build --cmd "sh build.sh"
local cc = require("gcpkg.build.cc")

return {
    name = "py-werkzeug-01-basic",
    dependencies = { "py-werkzeug--pallets" },
    build = function(ctx)
        local bin = cc.executable {
            cxx = true,
            sources = { "src/main.cpp" },
            output = ctx.build_dir .. "/py_werkzeug_01_basic",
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
            tag = "py-werkzeug-01-basic",
        }
        gcpkg.log.step("built " .. bin)
        return {}
    end,
}
