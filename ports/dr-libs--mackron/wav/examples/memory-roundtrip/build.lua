-- Direct gcpkg build (cc.executable) for dr-wav-memory-roundtrip
-- Also supports in this same directory:
--   gcpkg build --system cmake
--   gcpkg build --system meson
--   gcpkg build --system gn
--   gcpkg build --system makefile
--   gcpkg build --cmd "sh build.sh"
local util = require("gcpkg.util")

return {
    name = "dr-wav-memory-roundtrip",
    dependencies = { "dr-libs--mackron/wav" },
    build = function(ctx)
        local cc = ctx.use("plugins/systems/cc")
        local bin = cc.executable {
            cxx = false,
            sources = { "src/main.c" },
            output = ctx.build_dir .. "/dr_wav_memory_roundtrip",
            outdir = ctx.build_dir .. "/obj",
            includes = ctx.includes,
            libdirs = ctx.libdirs,
            libs = util.concat(ctx.libs or {}, { "m" }),
            link_flags = ctx.link_flags,
            defines = ctx.defines,
            flags = { "-std=c11", "-O2" },
            cwd = ctx.project_dir,
            compiler = ctx.compiler and ctx.compiler.cc or nil,
            record = ctx.record,
            exec = ctx.exec,
            log = ctx.log,
            tag = "dr-wav-memory-roundtrip",
        }
        gcpkg.log.step("built " .. bin)
        return {}
    end,
}
