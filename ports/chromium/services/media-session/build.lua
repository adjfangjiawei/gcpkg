-- Pure build procedure for chromium/services/media-session (//services/media_session:media_session; all static metadata lives in features.yaml).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//services/media_session:media_session",
            header_dirs = { "services/media_session" },
            lib_names = { "service_media_session" },
        })
    end,
}
