local cc = require("gcpkg.build.cc")
local util = require("gcpkg.util")

return {
    name = "poco_foundation_sha256_uuid",
    version = "0.1.0",
    dependencies = { "poco-foundation" },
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
            tag = "poco_foundation_sha256_uuid",
        }
        local linkFlags = util.deepcopy(ctx.link_flags or {})
        linkFlags[#linkFlags + 1] = "-lpthread"
        linkFlags[#linkFlags + 1] = "-ldl"
        local binary = cc.link {
            objects = objects,
            output = ctx.build_dir .. "/poco_foundation_sha256_uuid",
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
