-- Direct gcpkg build (cc.executable) for tomlplusplus-parse_toml
-- Also supports in this same directory:
--   gcpkg build --system cmake
--   gcpkg build --system meson
--   gcpkg build --system gn
--   gcpkg build --system makefile
--   gcpkg build --cmd "sh build.sh"

return {
    name = "tomlplusplus-parse_toml",
    dependencies = { "tomlplusplus--marzer" },
    build = function(ctx)
        local cc = ctx.use("plugins/systems/cc")
        local bin = cc.executable {
            cxx = true,
            sources = { "main.cpp" },
            output = ctx.build_dir .. "/tomlplusplus_parse_toml",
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
            tag = "tomlplusplus-parse_toml",
        }
        gcpkg.log.step("built " .. bin)
        return {}
    end,
}
