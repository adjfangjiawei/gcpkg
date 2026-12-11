-- chromium-crypto -- fine-grained atomic Chromium component (//crypto:crypto).
return {
    name = "chromium/crypto",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic crypto wrappers (SHA2, HMAC, AES-GCM, ECDSA, HKDF)",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/base/memory", "boringssl--google/crypto" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//crypto:crypto",
            header_dirs = { "crypto" },
            lib_names = { "crcrypto" },
        })
    end,
}
