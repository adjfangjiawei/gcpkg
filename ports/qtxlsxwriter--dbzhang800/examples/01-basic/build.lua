-- Direct gcpkg build (cc.executable) for qtxlsxwriter-01-basic
-- Also supports in this same directory:
--   gcpkg build --system cmake
--   gcpkg build --system meson
--   gcpkg build --system gn
--   gcpkg build --system makefile
--   gcpkg build --cmd "sh build.sh"

return {
    name = "qtxlsxwriter-01-basic",
    dependencies = { "qtxlsxwriter--dbzhang800" },
    build = function(ctx)
        local cc = ctx.use("plugins/systems/cc")
        local bin = cc.executable {
            cxx = true,
            sources = { "src/main.cpp" },
            output = ctx.build_dir .. "/qtxlsxwriter_01_basic",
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
            tag = "qtxlsxwriter-01-basic",
        }
        gcpkg.log.step("built " .. bin)
        return {}
    end,
}
