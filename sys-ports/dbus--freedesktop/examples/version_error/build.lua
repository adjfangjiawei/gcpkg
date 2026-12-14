-- Direct gcpkg build (cc.executable) for dbus-version_error
-- Also supports in this same directory:
--   gcpkg build --system cmake
--   gcpkg build --system meson
--   gcpkg build --system gn
--   gcpkg build --system makefile
--   gcpkg build --cmd "sh build.sh"

return {
    name = "dbus-version_error",
    dependencies = { "system-lib/dbus--freedesktop" },
    build = function(ctx)
        local cc = ctx.use("plugins/systems/cc")
        local bin = cc.executable {
            cxx = false,
            sources = { "main.c" },
            output = ctx.build_dir .. "/dbus_version_error",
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
            tag = "dbus-version_error",
        }
        gcpkg.log.step("built " .. bin)
        return {}
    end,
}
