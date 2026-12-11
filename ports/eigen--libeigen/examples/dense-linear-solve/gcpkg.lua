local cc = require("gcpkg.build.cc")
local util = require("gcpkg.util")

return {
    name = "eigen_dense",
    version = "0.1.0",
    dependencies = { "eigen" },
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
            tag = "eigen_dense",
        }
        local linkFlags = util.deepcopy(ctx.link_flags or {})

        local binary = cc.link {
            objects = objects,
            output = ctx.build_dir .. "/eigen_dense",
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
