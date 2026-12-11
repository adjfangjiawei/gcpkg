-- Canonical gcpkg example for robin-hood-hashing: robin_hood::unordered_flat_map lookup demo
local cc = require("gcpkg.build.cc")
local util = require("gcpkg.util")

return {
    name = "robin-hood-hashing-flat_map",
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
            tag = "robin-hood-hashing-flat_map",
            cxx = true,
            output = util.join(ctx.build_dir, "robin-hood-hashing-flat_map"),
        }
    end,
}
