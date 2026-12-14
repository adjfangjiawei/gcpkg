-- wasmtime-c 30.0.2 -- standalone WebAssembly runtime C/C++ API (libwasmtime).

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
        local fs = ctx.fs
        local _spec = (function()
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
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
