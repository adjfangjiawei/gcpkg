-- Canonical gcpkg example for soxr: soxr umbrella exercising both libsoxr and libsoxr-lsr
local cc = require("gcpkg.build.cc")
local util = require("gcpkg.util")

return {
    name = "soxr-umbrella_resample",
    build = function(ctx)
        local libs = {}
        for _, l in ipairs(ctx.libs or {}) do
            libs[#libs + 1] = l
        end
        for _, l in ipairs({ "m" }) do
            libs[#libs + 1] = l
        end
        return cc.executable {
            sources = { util.join(ctx.project_dir, "main.c") },
            includes = ctx.includes or {},
            libdirs = ctx.libdirs or {},
            libs = libs,
            link_flags = ctx.link_flags or {},
            flags = { "-std=c11" },
            cwd = ctx.project_dir,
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
