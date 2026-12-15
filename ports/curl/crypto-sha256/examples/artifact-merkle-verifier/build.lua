return {
    build = function(ctx)
        local cc = ctx.use("plugins/systems/cc")
        cc.executable(ctx, {
            name = "artifact-merkle-verifier",
            sources = { "src/main.cpp" },
            std = "c++20",
            deps = {
                "ports/curl/crypto-sha256",
                "ports/curl/crypto-hmac",
                "ports/curl/base64",
                "ports/xxhash--cyan4973/xxh64",
            },
        })
    end,
}
