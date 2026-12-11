-- chromium-services-device -- fine-grained atomic Chromium component (//services/device:device).
return {
    name = "chromium/services/device",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic services/device: USB/HID/Bluetooth/Geolocation/Battery hardware service",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/mojo/bindings" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//services/device:device",
            header_dirs = { "services/device" },
            lib_names = { "service_device" },
        })
    end,
}
