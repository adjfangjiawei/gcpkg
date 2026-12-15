return {
    build = function(ctx)
        local cc = ctx.use("plugins/systems/cc")
        cc.executable(ctx, {
            name = "egress-route-debugger",
            sources = { "src/main.cpp" },
            std = "c++20",
            deps = { "ports/curl/noproxy" },
        })
    end,
}
