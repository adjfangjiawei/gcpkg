-- chromium-components-crash -- fine-grained atomic Chromium component (//components/crash:crash).
return {
    name = "chromium/components/crash",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/crash: Chromium Crashpad integration & minidump uploader",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "crashpad--chromium" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/crash:crash",
            header_dirs = { "components/crash" },
            lib_names = { "crash" },
        })
    end,
}
