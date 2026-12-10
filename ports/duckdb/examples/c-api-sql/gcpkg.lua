local cc = require("gcpkg.build.cc")
local util = require("gcpkg.util")

return {
    name = "duckdb_c_demo",
    version = "0.1.0",
    dependencies = { "duckdb" },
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
            tag = "duckdb_c_demo",
        }
        local linkFlags = util.deepcopy(ctx.link_flags or {})
        linkFlags[#linkFlags + 1] = "-lstdc++"
        linkFlags[#linkFlags + 1] = "-lpthread"
        linkFlags[#linkFlags + 1] = "-ldl"
        linkFlags[#linkFlags + 1] = "-lm"
        local binary = cc.link {
            objects = objects,
            output = ctx.build_dir .. "/duckdb_c_demo",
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
