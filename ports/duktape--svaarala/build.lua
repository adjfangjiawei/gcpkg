-- duktape 2.7.0 -- embeddable E5/E5.1 JavaScript engine in C.
local recipe = require("gcpkg.recipe")
local cc = require("gcpkg.build.cc")
local fs = require("gcpkg.fs")

local function build(ctx)
    local incdir = ctx.prefix .. "/include"
    local libdir = ctx.prefix .. "/lib"
    fs.mkdirs(incdir)
    fs.mkdirs(libdir)
    local srcDir = ctx.src .. "/src"
    local objs = cc.compile {
        sources = { srcDir .. "/duktape.c" },
        includes = { srcDir },
        flags = { "-O2", "-fPIC" },
        cwd = ctx.src, outdir = ctx.build_dir .. "/obj",
        compiler = ctx.compiler.wrapper_cc,
        exec = ctx.exec, record = ctx.record, log = ctx.log, tag = "duktape",
    }
    local link = ctx.linkage and ctx.linkage() or "static"
    if link == "shared" then
        ctx.exec({ ctx.compiler.wrapper_cc, "-shared", "-o", libdir .. "/libduktape.so", objs[1], "-lm" },
                 { cwd = ctx.build_dir, log = ctx.log, env = ctx.env })
    else
        ctx.exec({ "ar", "rcs", libdir .. "/libduktape.a", objs[1] },
                 { cwd = ctx.build_dir, log = ctx.log, env = ctx.env })
    end
    ctx.exec({ "cp", "-a", srcDir .. "/duktape.h", srcDir .. "/duk_config.h", incdir .. "/" },
             { cwd = ctx.src, log = ctx.log })
    return { includes = { incdir }, libdirs = { libdir }, libs = { "duktape" }, link_flags = { "-lm" }, binaries = {}, compdb_files = {} }
end

return recipe.define {
    name = "duktape--svaarala",
    version = "2.7.0",
    license = "MIT",
    homepage = "https://duktape.org",
    description = "Embeddable JavaScript engine with a focus on portability and compact footprint",
    source = {
        url = "https://duktape.org/duktape-2.7.0.tar.xz",
        strip = 1,
    },
    dependencies = {},
    build = build,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "duktape" },
        link_flags = { "-lm" },
    },
}
