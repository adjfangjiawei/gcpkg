-- Canonical gcpkg example for zopfli: Zopfli umbrella verifying libzopfli and libzopflipng together
local cc = require("gcpkg.build.cc")
local util = require("gcpkg.util")

return {
    name = "zopfli-umbrella_check",
    build = function(ctx)
        local libs = {}
        for _, l in ipairs(ctx.libs or {}) do
            libs[#libs + 1] = l
        end
        for _, l in ipairs({  }) do
            libs[#libs + 1] = l
        end
        return cc.executable {
            sources = { util.join(ctx.project_dir, "main.cpp") },
            includes = ctx.includes or {},
            libdirs = ctx.libdirs or {},
            libs = libs,
            link_flags = ctx.link_flags or {},
            flags = { "-std=c++17" },
            cwd = ctx.project_dir,
            outdir = util.join(ctx.build_dir, "obj"),
            compiler = ctx.compiler.wrapper_cxx,
            exec = ctx.exec,
            record = ctx.record,
            log = ctx.log,
            tag = "zopfli-umbrella_check",
            cxx = true,
            output = util.join(ctx.build_dir, "zopfli-umbrella_check"),
        }
    end,
}
