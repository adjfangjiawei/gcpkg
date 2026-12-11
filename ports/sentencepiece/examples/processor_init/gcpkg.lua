-- Canonical gcpkg example for sentencepiece: SentencePiece processor instantiation and status check
local cc = require("gcpkg.build.cc")
local util = require("gcpkg.util")

return {
    name = "sentencepiece-processor_init",
    build = function(ctx)
        local libs = { "pthread" }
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
            tag = "sentencepiece-processor_init",
            cxx = true,
            output = util.join(ctx.build_dir, "sentencepiece-processor_init"),
        }
    end,
}
