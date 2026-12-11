-- Canonical gcpkg example for range-v3: range-v3 lazy transform and filter pipeline
local cc = require("gcpkg.build.cc")
local util = require("gcpkg.util")

return {
    name = "range-v3-views_pipeline",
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
            tag = "range-v3-views_pipeline",
            cxx = true,
            output = util.join(ctx.build_dir, "range-v3-views_pipeline"),
        }
    end,
}
