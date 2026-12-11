local cc = require("gcpkg.build.cc")
local util = require("gcpkg.util")

return {
    name = "cjson-utils-patch",
    version = "0.1.0",
    dependencies = { "cjson-utils" },
    build = function(ctx)
        local objects = cc.compile {
            sources = { "src/main.c" },
            includes = ctx.includes,
            defines = ctx.defines,
            flags = { "-std=c11", "-O2", "-Wall" },
            outdir = ctx.build_dir .. "/obj",
            cwd = ctx.project_dir,
            compiler = ctx.compiler.cc,
            exec = ctx.exec,
            record = ctx.record,
            log = ctx.log,
            tag = "cjson-utils-patch",
        }
        local linkFlags = util.deepcopy(ctx.link_flags or {})
        local binary = cc.link {
            objects = objects,
            output = ctx.build_dir .. "/cjson-utils-patch",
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
