-- Canonical gcpkg example for googletest--google/gmock: define a mock interface and verify expectation
local cc = require("gcpkg.build.cc")
local util = require("gcpkg.util")

return {
    name = "googletest-gmock-basic",
    build = function(ctx)
        local link_flags = {}
        for _, f in ipairs(ctx.link_flags or {}) do
            link_flags[#link_flags + 1] = f
        end
        return cc.executable {
            sources = { util.join(ctx.project_dir, "main.cpp") },
            includes = ctx.includes or {},
            defines = ctx.defines or {},
            libdirs = ctx.libdirs or {},
            libs = ctx.libs or {},
            link_flags = link_flags,
            flags = { "-std=c++17" },
            cwd = ctx.project_dir,
            outdir = util.join(ctx.build_dir, "obj"),
            compiler = ctx.compiler.wrapper_cxx,
            exec = ctx.exec,
            record = ctx.record,
            log = ctx.log,
            tag = "googletest-gmock-basic",
            cxx = true,
            output = util.join(ctx.build_dir, "googletest-gmock-basic"),
        }
    end,
}
