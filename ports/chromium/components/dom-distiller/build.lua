-- Pure build procedure for chromium/components/dom-distiller (//components/dom_distiller:dom_distiller; all static metadata lives in features.yaml).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/dom_distiller:dom_distiller",
            header_dirs = { "components/dom_distiller" },
            lib_names = { "dom_distiller" },
        })
    end,
}
