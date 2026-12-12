-- dawn-wire -- atomic dawn component port (//src/dawn/wire:wire).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//src/dawn/wire:wire",
            header_dirs = { "include/dawn/wire" },
            lib_names = { "dawn_wire" },
        })
    end,
}
