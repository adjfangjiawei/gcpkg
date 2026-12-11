-- chromium-components-safe-browsing -- fine-grained atomic Chromium component (//components/safe_browsing:safe_browsing).
return {
    name = "chromium/components/safe-browsing",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/safe_browsing: Phishing & malware hash-prefix URL protection",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/url", "protobuf-lite--protocolbuffers" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/safe_browsing:safe_browsing",
            header_dirs = { "components/safe_browsing" },
            lib_names = { "safe_browsing" },
        })
    end,
}
