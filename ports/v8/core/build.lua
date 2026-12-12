-- v8-core -- atomic v8 component port (//:v8_monolith).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//:v8_monolith",
            header_dirs = { "include" },
            lib_names = { "v8_monolith" },
        })
    end,
}
