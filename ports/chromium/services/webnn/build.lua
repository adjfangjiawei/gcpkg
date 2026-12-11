-- chromium-services-webnn -- fine-grained atomic Chromium component (//services/webnn:webnn).
return {
    name = "chromium/services/webnn",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic services/webnn: W3C WebNN hardware neural-network graph service",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/mojo/bindings" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//services/webnn:webnn",
            header_dirs = { "services/webnn" },
            lib_names = { "service_webnn" },
        })
    end,
}
