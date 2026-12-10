local cc = require("gcpkg.build.cc")
local util = require("gcpkg.util")

return {
    name = "gtest_core_param",
    version = "0.1.0",
    dependencies = { "gtest-core" },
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
            tag = "gtest_core_param",
        }
        local linkFlags = util.deepcopy(ctx.link_flags or {})
        linkFlags[#linkFlags + 1] = "-lpthread"
        local binary = cc.link {
            objects = objects,
            output = ctx.build_dir .. "/gtest_core_param",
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
