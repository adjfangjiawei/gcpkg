-- Canonical gcpkg example for soxr: soxr umbrella exercising both libsoxr and libsoxr-lsr
local cc = require("gcpkg.build.cc")
local util = require("gcpkg.util")

return {
    name = "soxr-umbrella_resample",
    build = function(ctx)
        local libs = { "m" }
        for _, l in ipairs(ctx.dep_libs or {}) do
            libs[#libs + 1] = l
        end
        return cc.executable {
            sources = { util.join(ctx.dir, "main.c") },
            includes = ctx.dep_includes or {},
            libdirs = ctx.dep_libdirs or {},
            libs = libs,
            link_flags = ctx.dep_link_flags or {},
            flags = { "-std=c11" },
            cwd = ctx.dir,
            outdir = util.join(ctx.build_dir, "obj"),
            compiler = ctx.compiler.wrapper_cc,
            exec = ctx.exec,
            record = ctx.record,
            log = ctx.log,
            tag = "soxr-umbrella_resample",
            cxx = false,
            output = util.join(ctx.build_dir, "soxr-umbrella_resample"),
        }
    end,
}
