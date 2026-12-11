-- Canonical gcpkg example for tree-sitter: tree-sitter parser allocation and cleanup
local cc = require("gcpkg.build.cc")
local util = require("gcpkg.util")

return {
    name = "tree-sitter-parser_lifecycle",
    build = function(ctx)
        local libs = {}
        for _, l in ipairs(ctx.libs or {}) do
            libs[#libs + 1] = l
        end
        for _, l in ipairs({  }) do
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
            tag = "tree-sitter-parser_lifecycle",
            cxx = false,
            output = util.join(ctx.build_dir, "tree-sitter-parser_lifecycle"),
        }
    end,
}
