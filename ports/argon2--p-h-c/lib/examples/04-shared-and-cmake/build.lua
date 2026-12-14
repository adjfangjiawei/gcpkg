-- Direct gcpkg build (cc.executable) for argon2-lib-04-shared-and-cmake
-- Also supports in this same directory:
--   gcpkg build --system cmake
--   gcpkg build --system meson
--   gcpkg build --system gn
--   gcpkg build --system makefile
--   gcpkg build --cmd "sh build.sh"

return {
    name = "argon2-lib-04-shared-and-cmake",
    dependencies = { "argon2--p-h-c/lib", "libargon2" },
    build = function(ctx)
        local cc = ctx.use("plugins/systems/cc")
        local bin = cc.executable {
            cxx = false,
            sources = { "src/main.c" },
            output = ctx.build_dir .. "/argon2_lib_04_shared_and_cmake",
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
            tag = "argon2-lib-04-shared-and-cmake",
        }
        gcpkg.log.step("built " .. bin)
        return {}
    end,
}
