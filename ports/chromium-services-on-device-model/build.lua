-- chromium-services-on-device-model -- fine-grained atomic Chromium component (//services/on_device_model:on_device_model).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-services-on-device-model",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic services/on_device_model: Local GPU/CPU LLM on-device inference service",
    dependencies = { "chromium-src", "depot-tools", "chromium-mojo-bindings" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//services/on_device_model:on_device_model",
            header_dirs = { "services/on_device_model" },
            lib_names = { "service_on_device_model" },
        })
    end,
}
