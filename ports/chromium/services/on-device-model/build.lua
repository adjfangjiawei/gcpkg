-- chromium-services-on-device-model -- fine-grained atomic Chromium component (//services/on_device_model:on_device_model).
return {
    name = "chromium/services/on-device-model",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic services/on_device_model: Local GPU/CPU LLM on-device inference service",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/mojo/bindings" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//services/on_device_model:on_device_model",
            header_dirs = { "services/on_device_model" },
            lib_names = { "service_on_device_model" },
        })
    end,
}
