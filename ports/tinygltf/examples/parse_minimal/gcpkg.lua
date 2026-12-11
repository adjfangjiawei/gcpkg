-- Canonical gcpkg example for tinygltf: TinyGLTF minimal JSON glTF 2.0 model load
local cc = require("gcpkg.build.cc")
local util = require("gcpkg.util")

return {
    name = "tinygltf-parse_minimal",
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
            tag = "tinygltf-parse_minimal",
            cxx = true,
            output = util.join(ctx.build_dir, "tinygltf-parse_minimal"),
        }
    end,
}
