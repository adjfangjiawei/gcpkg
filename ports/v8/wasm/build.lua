-- v8-wasm -- atomic v8 component port (//:v8_base_without_compiler).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//:v8_base_without_compiler",
            header_dirs = { "src/wasm" },
            lib_names = { "v8_wasm" },
        })
    end,
}
