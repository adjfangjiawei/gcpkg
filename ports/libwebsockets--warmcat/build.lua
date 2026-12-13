-- libwebsockets (`ports/libwebsockets--warmcat`).
return {
    build = function(ctx)
        if ctx.mode == "apt" then
            local ch = ctx.use("plugins/channels/apt")
            return ch.install(ctx, ctx.mode_def and ctx.mode_def.channel or {})
        end
        local recipe = ctx.use("plugins/recipe")
        local args = {
            "-DLWS_WITHOUT_TESTAPPS=ON",
            "-DLWS_WITHOUT_TEST_CLIENT=ON",
            "-DLWS_WITHOUT_TEST_SERVER=ON",
            "-DLWS_WITH_MINIMAL_EXAMPLES=OFF",
        }
        if not (ctx.features and ctx.features.tls) then args[#args + 1] = "-DLWS_WITH_SSL=OFF" end
        local spec = recipe.define {
            kind = "cmake",
            cmake = { args = args },
            exports = {
                includes = { "@PREFIX@/include" },
                libdirs = { "@LIBDIR@" },
                libs = { "websockets" },
            },
        }
        return spec.build(ctx)
    end,
}
