local cc = require("gcpkg.build.cc")
local util = require("gcpkg.util")

return {
    name = "opencl_hdr_ex",
    version = "0.1.0",
    dependencies = { "opencl-headers" },
    build = function(ctx)
        local objects = cc.compile {
            sources = { "main.c" },
            includes = ctx.includes,
            defines = ctx.defines,
            flags = { "-std=c11", "-O2", "-DCL_TARGET_OPENCL_VERSION=300" },
            outdir = ctx.build_dir .. "/obj",
            cwd = ctx.project_dir,
            compiler = ctx.compiler.cc,
            exec = ctx.exec,
            record = ctx.record,
            log = ctx.log,
            tag = "opencl_hdr_ex",
        }
        local linkFlags = util.deepcopy(ctx.link_flags or {})

        local binary = cc.link {
            objects = objects,
            output = ctx.build_dir .. "/opencl_hdr_ex",
            libdirs = ctx.libdirs,
            libs = ctx.libs,
            flags = linkFlags,
            cwd = ctx.project_dir,
            compiler = ctx.compiler.cc,
            exec = ctx.exec,
            log = ctx.log,
        }
        gcpkg.log.step("built " .. binary)
        return {}
    end,
}
