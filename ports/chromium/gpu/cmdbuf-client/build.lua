-- Pure build procedure for chromium/gpu/cmdbuf-client (//gpu/command_buffer/client:client; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//gpu/command_buffer/client:client",
            header_dirs = { "gpu/command_buffer/client" },
            lib_names = { "gpu_cmdbuf_client" },
        })
    end,
}
