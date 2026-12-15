return {
    build = function(ctx)
        local cc = ctx.use("plugins/systems/cc")
        cc.executable(ctx, {
            name = "tls-cipher-auditor",
            sources = { "src/main.cpp" },
            std = "c++20",
            deps = { "ports/curl/vtls-cipher-suite" },
        })
    end,
}
