return {
    build = function(ctx)
        ctx.install_plugin_files({
            { src = "plugin.lua", dst = "plugin.lua" },
            { src = "src/InterceptMain.cpp", dst = "share/gcpkg/src/InterceptMain.cpp" },
        })
    end,
}
