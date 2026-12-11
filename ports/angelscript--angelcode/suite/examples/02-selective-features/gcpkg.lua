local cc = require("gcpkg.build.cc")
local util = require("gcpkg.util")

return {
    name = "as-suite-selective",
    version = "0.1.0",
    dependencies = { "angelscript-suite" },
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
            tag = "as-suite-selective",
        }
        local linkFlags = util.deepcopy(ctx.link_flags or {})
        linkFlags[#linkFlags + 1] = "-lpthread"
        linkFlags[#linkFlags + 1] = "-lm"
        local binary = cc.link {
            objects = objects,
            output = ctx.build_dir .. "/as-suite-selective",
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
