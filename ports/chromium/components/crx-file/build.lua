-- chromium-components-crx-file -- fine-grained atomic Chromium component (//components/crx_file:crx_file).
return {
    name = "chromium/components/crx-file",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/crx_file: CRX3 signed extension archive verifier & unpacker",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/crypto", "protobuf--protocolbuffers/lite" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/crx_file:crx_file",
            header_dirs = { "components/crx_file" },
            lib_names = { "crx_file" },
        })
    end,
}
