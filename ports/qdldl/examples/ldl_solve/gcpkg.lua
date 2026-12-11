local cc = require("gcpkg.build.cc")
local util = require("gcpkg.util")

return {
    name = "qdldl_ldl_solve",
    version = "0.1.0",
    dependencies = { "qdldl" },
    build = function(ctx)
        local objects = cc.compile {
            sources = { "main.c" },
            includes = ctx.includes,
            defines = ctx.defines,
            flags = { "-std=c11", "-O2", "-Wall" },
            outdir = ctx.build_dir .. "/obj",
            cwd = ctx.project_dir,
            compiler = ctx.compiler.wrapper_cc,
            exec = ctx.exec,
            record = ctx.record,
            log = ctx.log,
            tag = "qdldl_ldl_solve",
        }
        local linkFlags = util.deepcopy(ctx.link_flags or {})
        linkFlags[#linkFlags + 1] = "-lm"
        local binary = cc.link {
            objects = objects,
            output = ctx.build_dir .. "/qdldl_ldl_solve",
            libdirs = ctx.libdirs,
            libs = ctx.libs,
            flags = linkFlags,
            cwd = ctx.project_dir,
            compiler = ctx.compiler.wrapper_cc,
            exec = ctx.exec,
            log = ctx.log,
        }
        gcpkg.log.step("built " .. binary)
        return {}
    end,
}
