-- Canonical gcpkg example for sqlite3: SQLite3 in-memory database create/insert/select
local cc = require("gcpkg.build.cc")
local util = require("gcpkg.util")

return {
    name = "sqlite3-in_memory_sql",
    build = function(ctx)
        local libs = { "dl", "pthread", "m" }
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
            tag = "sqlite3-in_memory_sql",
            cxx = false,
            output = util.join(ctx.build_dir, "sqlite3-in_memory_sql"),
        }
    end,
}
