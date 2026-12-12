-- v8-compiler -- atomic v8 component port (//:v8_compiler).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//:v8_compiler",
            header_dirs = { "src/compiler" },
            lib_names = { "v8_compiler" },
        })
    end,
}
