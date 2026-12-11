-- Canonical gcpkg example for spirv-cross-core: SPIRV-Cross core parser version inspection
local cc = require("gcpkg.build.cc")
local util = require("gcpkg.util")

return {
    name = "spirv-cross-core-ir_version",
    build = function(ctx)
        local libs = {  }
        for _, l in ipairs(ctx.dep_libs or {}) do
            libs[#libs + 1] = l
        end
        return cc.executable {
            sources = { util.join(ctx.dir, "main.cpp") },
            includes = ctx.dep_includes or {},
            libdirs = ctx.dep_libdirs or {},
            libs = libs,
            link_flags = ctx.dep_link_flags or {},
            flags = { "-std=c++17" },
            cwd = ctx.dir,
            outdir = util.join(ctx.build_dir, "obj"),
            compiler = ctx.compiler.wrapper_cxx,
            exec = ctx.exec,
            record = ctx.record,
            log = ctx.log,
            tag = "spirv-cross-core-ir_version",
            cxx = true,
            output = util.join(ctx.build_dir, "spirv-cross-core-ir_version"),
        }
    end,
}
