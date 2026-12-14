-- Direct gcpkg build (cc.executable) for chromium-mini-chromium-base_strings_and_logging
-- Also supports in this same directory:
--   gcpkg build --system cmake
--   gcpkg build --system meson
--   gcpkg build --system gn
--   gcpkg build --system makefile
--   gcpkg build --cmd "sh build.sh"

return {
    name = "chromium-mini-chromium-base_strings_and_logging",
    dependencies = { "chromium/mini-chromium" },
    build = function(ctx)
        local cc = ctx.use("plugins/systems/cc")
        local bin = cc.executable {
            cxx = true,
            sources = { "main.cpp" },
            output = ctx.build_dir .. "/chromium_mini_chromium_base_strings_and_logging",
            outdir = ctx.build_dir .. "/obj",
            includes = ctx.includes,
            libdirs = ctx.libdirs,
            libs = ctx.libs,
            link_flags = ctx.link_flags,
            defines = ctx.defines,
            flags = { "-std=c++20", "-O2" },
            cwd = ctx.project_dir,
            compiler = ctx.compiler and ctx.compiler.cxx or nil,
            record = ctx.record,
            exec = ctx.exec,
            log = ctx.log,
            tag = "chromium-mini-chromium-base_strings_and_logging",
        }
        gcpkg.log.step("built " .. bin)
        return {}
    end,
}
