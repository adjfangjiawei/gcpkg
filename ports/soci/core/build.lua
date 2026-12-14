-- soci-core 4.0.3 -- atomic SOCI core library (without database backends).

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
        local _spec = (function()
return recipe.cmake {
    cmake = {
        defines = {
            SOCI_TESTS = "OFF",
            SOCI_EMPTY = "OFF",
            SOCI_DB2 = "OFF",
            SOCI_FIREBIRD = "OFF",
            SOCI_MYSQL = "OFF",
            SOCI_ODBC = "OFF",
            SOCI_ORACLE = "OFF",
            SOCI_POSTGRESQL = "OFF",
            SOCI_SQLITE3 = "OFF",
            WITH_BOOST = "OFF",
            WITH_DB2 = "OFF",
            WITH_FIREBIRD = "OFF",
            WITH_MYSQL = "OFF",
            WITH_ODBC = "OFF",
            WITH_ORACLE = "OFF",
            WITH_POSTGRESQL = "OFF",
            WITH_SQLITE3 = "OFF",
        },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "soci_core" },
        binaries = {},
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
