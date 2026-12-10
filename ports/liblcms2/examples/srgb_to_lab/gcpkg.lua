local cc = require("gcpkg.build.cc")
local util = require("gcpkg.util")

return {
    name = "srgb_lab",
    version = "0.1.0",
    dependencies = { "liblcms2" },
    build = function(ctx)
        local objects = cc.compile {
            sources = { "main.c" },
            includes = ctx.includes,
            defines = ctx.defines,
            flags = { "-std=c11", "-O2", "-Wall" },
            outdir = ctx.build_dir .. "/obj",
            cwd = ctx.project_dir,
            compiler = ctx.compiler.cc,
            exec = ctx.exec,
            record = ctx.record,
            log = ctx.log,
            tag = "srgb_lab",
        }
        local linkFlags = util.deepcopy(ctx.link_flags or {})
        linkFlags[#linkFlags + 1] = "-lm"
        linkFlags[#linkFlags + 1] = "-lpthread"
        local binary = cc.link {
            objects = objects,
            output = ctx.build_dir .. "/srgb_lab",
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
