-- qt-printsupport 6.8.2 -- atomic Qt 6 QtPrintSupport submodule port.
local util = require("gcpkg.util")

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
return recipe.cmake {
    cmake = {
        generator = "Ninja",
        no_probe = false,
        defines = function(ctx)
            local core = ctx.dep("qt-core")
            local d = { CMAKE_INSTALL_LIBDIR = "lib" }
            if core and core.prefix then
                d.QT_HOST_PATH = core.prefix
            end
            return d
        end,
    },
    post_install = function(ctx)
        -- Prune lower-layer QtBase libs/headers owned by sibling atomic ports so
        -- this prefix installs ONLY Qt6PrintSupport with zero file/symbol duplication.
        for _, lib in ipairs({ "Qt6Network", "Qt6Sql", "Qt6Test", "Qt6DBus", "Qt6Gui", "Qt6OpenGL", "Qt6Widgets", "Qt6Core", "Qt6Xml", "Qt6Concurrent" }) do
            for _, ext in ipairs({ ".a", ".so", ".prl" }) do
                fs.rm(util.join(ctx.prefix, "lib", "lib" .. lib .. ext))
            end
            fs.rm(util.join(ctx.prefix, "lib", "cmake", lib))
            fs.rm(util.join(ctx.prefix, "lib", "pkgconfig", lib .. ".pc"))
        end
        for _, hdr in ipairs({ "QtNetwork", "QtSql", "QtTest", "QtDBus", "QtGui", "QtOpenGL", "QtWidgets", "QtCore", "QtXml", "QtConcurrent" }) do
            fs.rm(util.join(ctx.prefix, "include", hdr))
        end
    end,
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/QtPrintSupport" },
        libdirs = { "@LIBDIR@" },
        libs = { "Qt6PrintSupport" },
        binaries = {},
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
