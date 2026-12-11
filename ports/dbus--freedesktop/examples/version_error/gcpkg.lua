-- Canonical gcpkg example for dbus--freedesktop: Query libdbus runtime version and initialize a DBusError
local cc = require("gcpkg.build.cc")
local util = require("gcpkg.util")

return {
    name = "dbus-freedesktop-version_error",
    build = function(ctx)
        local link_flags = {}
        for _, f in ipairs(ctx.link_flags or {}) do
            link_flags[#link_flags + 1] = f
        end
        return cc.executable {
            sources = { util.join(ctx.project_dir, "main.c") },
            includes = ctx.includes or {},
            defines = ctx.defines or {},
            libdirs = ctx.libdirs or {},
            libs = ctx.libs or {},
            link_flags = link_flags,
            flags = { "-std=c11" },
            cwd = ctx.project_dir,
            outdir = util.join(ctx.build_dir, "obj"),
            compiler = ctx.compiler.wrapper_cc,
            exec = ctx.exec,
            record = ctx.record,
            log = ctx.log,
            tag = "dbus-freedesktop-version_error",
            cxx = false,
            output = util.join(ctx.build_dir, "dbus-freedesktop-version_error"),
        }
    end,
}
