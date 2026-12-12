-- dawn-common -- atomic dawn component port (//src/dawn/common:common).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//src/dawn/common:common",
            header_dirs = { "src/dawn/common" },
            lib_names = { "dawn_common" },
        })
    end,
}
