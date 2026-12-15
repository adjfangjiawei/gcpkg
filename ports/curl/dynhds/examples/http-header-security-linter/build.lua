return {
    build = function(ctx)
        local cc = ctx.use("plugins/systems/cc")
        cc.executable(ctx, {
            name = "http-header-security-linter",
            sources = { "src/main.cpp" },
            std = "c++20",
            deps = { "ports/curl/dynhds" },
        })
    end,
}
