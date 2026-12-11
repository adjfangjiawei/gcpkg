local cc = require("gcpkg.build.cc")
local util = require("gcpkg.util")

return {
    name = "absl-base-raw-logging",
    version = "0.1.0",
    dependencies = { "absl-base" },
    build = function(ctx)
        local objects = cc.compile {
            sources = { "src/main.cpp" },
            includes = ctx.includes,
            defines = ctx.defines,
            flags = { "-std=c++17", "-O2", "-Wall" },
            outdir = ctx.build_dir .. "/obj",
            cwd = ctx.project_dir,
            compiler = ctx.compiler.cxx,
            exec = ctx.exec,
            record = ctx.record,
            log = ctx.log,
            tag = "absl-base-raw-logging",
        }
        local linkFlags = util.deepcopy(ctx.link_flags or {})
        local binary = cc.link {
            objects = objects,
            output = ctx.build_dir .. "/absl-base-raw-logging",
            libdirs = ctx.libdirs,
            libs = ctx.libs,
            flags = linkFlags,
            cwd = ctx.project_dir,
            compiler = ctx.compiler.cxx,
            exec = ctx.exec,
            log = ctx.log,
        }
        gcpkg.log.step("built " .. binary)
        return {}
    end,
}
