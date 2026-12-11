-- Canonical gcpkg example for alsa-lib--alsa-project: Query ALSA version, PCM format widths, and in-memory config
local cc = require("gcpkg.build.cc")
local util = require("gcpkg.util")

return {
    name = "alsa-lib-alsa-project-pcm_info",
    build = function(ctx)
        local link_flags = {}
        for _, f in ipairs(ctx.link_flags or {}) do
            link_flags[#link_flags + 1] = f
        end
        for _, d in ipairs(ctx.libdirs or {}) do
            link_flags[#link_flags + 1] = "-Wl,-rpath," .. d
        end
        return cc.executable {
            sources = { util.join(ctx.project_dir, "main.c") },
            includes = ctx.includes or {},
            defines = ctx.defines or {},
            libdirs = ctx.libdirs or {},
            libs = ctx.libs or {},
            link_flags = link_flags,
            flags = { "-std=c11" },
            cwd = ctx.project_dir,
            outdir = util.join(ctx.build_dir, "obj"),
            compiler = ctx.compiler.wrapper_cc,
            exec = ctx.exec,
            record = ctx.record,
            log = ctx.log,
            tag = "alsa-lib-alsa-project-pcm_info",
            cxx = false,
            output = util.join(ctx.build_dir, "alsa-lib-alsa-project-pcm_info"),
        }
    end,
}
