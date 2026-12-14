-- duktape 2.7.0 -- embeddable E5/E5.1 JavaScript engine in C.

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        if ctx.mode and ctx.mode ~= "source" and ctx.mode ~= "builtin" then
            if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
                local _ch = ctx.use(ctx.mode_def.channel.provider)
                return (_ch.install or _ch.install_pkg)(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
            elseif ctx.mode == "external" then
                return ctx.use("plugins/channels/external").bind_external(ctx, (ctx.mode_def and ctx.mode_def.probe) or {})
            end
        end
        local recipe = ctx.use("plugins/recipe")
        local cc = (ctx.has and ctx.has("plugins/systems/cc")) and ctx.use("plugins/systems/cc") or nil
        local fs = ctx.fs
        local _spec = (function()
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
    build = build,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "duktape" },
        link_flags = { "-lm" },
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
