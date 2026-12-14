-- Direct gcpkg build (cc.executable) for recastnavigation-detour-tilecache-tilecache_alloc
-- Also supports in this same directory:
--   gcpkg build --system cmake
--   gcpkg build --system meson
--   gcpkg build --system gn
--   gcpkg build --system makefile
--   gcpkg build --cmd "sh build.sh"

return {
    name = "recastnavigation-detour-tilecache-tilecache_alloc",
    dependencies = { "recastnavigation/detour-tilecache" },
    build = function(ctx)
        local cc = ctx.use("plugins/systems/cc")
        local bin = cc.executable {
            cxx = true,
            sources = { "main.cpp" },
            output = ctx.build_dir .. "/recastnavigation_detour_tilecache_tilecache_alloc",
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
            tag = "recastnavigation-detour-tilecache-tilecache_alloc",
        }
        gcpkg.log.step("built " .. bin)
        return {}
    end,
}
