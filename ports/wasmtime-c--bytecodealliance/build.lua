-- wasmtime-c 30.0.2 -- standalone WebAssembly runtime C/C++ API (libwasmtime).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")

local function build(ctx)
    fs.mkdirs(ctx.prefix .. "/include")
    fs.mkdirs(ctx.prefix .. "/lib")
    ctx.exec({ "cp", "-a", ctx.src .. "/include/.", ctx.prefix .. "/include/" }, { cwd = ctx.src, log = ctx.log })
    ctx.exec({ "cp", "-a", ctx.src .. "/lib/.", ctx.prefix .. "/lib/" }, { cwd = ctx.src, log = ctx.log })
    return {
        includes = { ctx.prefix .. "/include" },
        libdirs = { ctx.prefix .. "/lib" },
        libs = { "wasmtime" },
        binaries = {}, defines = {}, link_flags = { "-lpthread", "-ldl", "-lm" }, compdb_files = {},
    }
end

return recipe.define {
    build = build,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "wasmtime" },
        link_flags = { "-lpthread", "-ldl", "-lm" },
    },
}
