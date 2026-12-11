-- Canonical gcpkg example for libsoxr: libsoxr core one-shot sample-rate conversion
local cc = require("gcpkg.build.cc")
local util = require("gcpkg.util")

return {
    name = "libsoxr-resample_oneshot",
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
            tag = "libsoxr-resample_oneshot",
            cxx = false,
            output = util.join(ctx.build_dir, "libsoxr-resample_oneshot"),
        }
    end,
}
