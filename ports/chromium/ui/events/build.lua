-- Pure build procedure for chromium/ui/events (//ui/events:events; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//ui/events:events",
            header_dirs = { "ui/events" },
            lib_names = { "events" },
        })
    end,
}
