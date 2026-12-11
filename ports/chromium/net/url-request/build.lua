-- chromium-net-url-request -- fine-grained atomic Chromium component (//net:net).
return {
    name = "chromium/net/url-request",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium net atomic URLRequest & URLRequestContext lifecycle",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/net/http", "chromium/net/proxy-resolution" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//net:net",
            header_dirs = { "net/url_request" },
            lib_names = { "net_url_request" },
        })
    end,
}
