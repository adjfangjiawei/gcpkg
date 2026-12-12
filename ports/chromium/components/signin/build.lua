-- Pure build procedure for chromium/components/signin (//components/signin:signin; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/signin:signin",
            header_dirs = { "components/signin" },
            lib_names = { "signin" },
        })
    end,
}
