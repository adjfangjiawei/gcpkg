-- Pure build procedure for chromium/gpu/cmdbuf-service (//gpu/command_buffer/service:service; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//gpu/command_buffer/service:service",
            header_dirs = { "gpu/command_buffer/service" },
            lib_names = { "gpu_cmdbuf_service" },
        })
    end,
}
