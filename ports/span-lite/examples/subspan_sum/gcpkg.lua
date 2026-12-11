-- Canonical gcpkg example for span-lite: span-lite nonstd::span view and subspan
local cc = require("gcpkg.build.cc")
local util = require("gcpkg.util")

return {
    name = "span-lite-subspan_sum",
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
            tag = "span-lite-subspan_sum",
            cxx = true,
            output = util.join(ctx.build_dir, "span-lite-subspan_sum"),
        }
    end,
}
