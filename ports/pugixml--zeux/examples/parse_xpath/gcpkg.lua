local cc = require("gcpkg.build.cc")
local util = require("gcpkg.util")

return {
    name = "pugixml_parse_xpath",
    version = "0.1.0",
    dependencies = { "pugixml" },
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
            tag = "pugixml_parse_xpath",
        }
        local linkFlags = util.deepcopy(ctx.link_flags or {})

        local binary = cc.link {
            objects = objects,
            output = ctx.build_dir .. "/pugixml_parse_xpath",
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
