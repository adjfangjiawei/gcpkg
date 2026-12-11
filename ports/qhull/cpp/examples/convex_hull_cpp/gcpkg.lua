local cc = require("gcpkg.build.cc")
local util = require("gcpkg.util")

return {
    name = "libqhull_cpp_convex_hull_cpp",
    version = "0.1.0",
    dependencies = { "libqhull-cpp" },
    build = function(ctx)
        local objects = cc.compile {
            sources = { "main.cpp" },
            includes = ctx.includes,
            defines = ctx.defines,
            flags = { "-std=c++17", "-O2", "-Wall" },
            outdir = ctx.build_dir .. "/obj",
            cwd = ctx.project_dir,
            compiler = ctx.compiler.wrapper_cxx,
            exec = ctx.exec,
            record = ctx.record,
            log = ctx.log,
            tag = "libqhull_cpp_convex_hull_cpp",
        }
        local linkFlags = util.deepcopy(ctx.link_flags or {})
        linkFlags[#linkFlags + 1] = "-lm"
        local binary = cc.link {
            objects = objects,
            output = ctx.build_dir .. "/libqhull_cpp_convex_hull_cpp",
            libdirs = ctx.libdirs,
            libs = ctx.libs,
            flags = linkFlags,
            cwd = ctx.project_dir,
            compiler = ctx.compiler.wrapper_cxx,
            exec = ctx.exec,
            log = ctx.log,
        }
        gcpkg.log.step("built " .. binary)
        return {}
    end,
}
