-- Pure build procedure for chromium/blink/webaudio (//third_party/blink/renderer/modules/webaudio:webaudio; all static metadata lives in features.yaml).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//third_party/blink/renderer/modules/webaudio:webaudio",
            header_dirs = { "third_party/blink/renderer/modules/webaudio" },
            lib_names = { "blink_webaudio" },
        })
    end,
}
