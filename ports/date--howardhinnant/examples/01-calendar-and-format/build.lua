-- Native gcpkg direct build via `plugins/systems/cc` (ZERO legacy require("gcpkg.build.cc"))
local util = require("gcpkg.util")
return {
    name = "01-calendar-and-format",
    dependencies = { "ports/date--howardhinnant" },
    build = function(ctx)
        local cc = ctx.use("plugins/systems/cc")
        local cc = ctx.use("plugins/systems/cc")
        return cc.executable({
            cxx = true,
            sources = { util.join(ctx.project_dir, "src", "main.cpp") },
            output = util.join(ctx.build_dir, "01_calendar_and_format"),
            includes = ctx.includes,
            libdirs = ctx.libdirs,
            libs = ctx.libs,
            link_flags = ctx.link_flags,
            defines = ctx.defines,
            flags = { "-std=c++17", "-O2" },
            cwd = ctx.project_dir,
            exec = ctx.exec,
            log = ctx.log,
        })
    end,
}
