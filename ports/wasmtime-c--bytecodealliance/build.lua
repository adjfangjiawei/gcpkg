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
    name = "wasmtime-c--bytecodealliance",
    version = "30.0.2",
    license = "Apache-2.0",
    homepage = "https://wasmtime.dev",
    description = "Fast and secure WebAssembly runtime C/C++ embedding API (libwasmtime)",
    source = {
        url = "https://github.com/bytecodealliance/wasmtime/releases/download/v30.0.2/wasmtime-v30.0.2-x86_64-linux-c-api.tar.xz",
        strip = 1,
    },
    dependencies = {},
    build = build,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "wasmtime" },
        link_flags = { "-lpthread", "-ldl", "-lm" },
    },
}
