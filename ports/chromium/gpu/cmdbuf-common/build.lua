-- Pure build procedure for chromium/gpu/cmdbuf-common (//gpu/command_buffer/common:common; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//gpu/command_buffer/common:common",
            header_dirs = { "gpu/command_buffer/common" },
            lib_names = { "gles2_cmd_helper" },
        })
    end,
}
