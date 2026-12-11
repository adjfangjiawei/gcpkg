-- chromium-components-dom-distiller -- fine-grained atomic Chromium component (//components/dom_distiller:dom_distiller).
return {
    name = "chromium/components/dom-distiller",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/dom_distiller: Reader-mode article extraction engine",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/base/json", "chromium/url" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/dom_distiller:dom_distiller",
            header_dirs = { "components/dom_distiller" },
            lib_names = { "dom_distiller" },
        })
    end,
}
