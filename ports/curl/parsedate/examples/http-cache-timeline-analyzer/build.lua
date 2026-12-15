return {
    build = function(ctx)
        local cc = ctx.use("plugins/systems/cc")
        cc.executable(ctx, {
            name = "http-cache-timeline-analyzer",
            sources = { "src/main.cpp" },
            std = "c++20",
            deps = { "ports/curl/parsedate" },
        })
    end,
}
