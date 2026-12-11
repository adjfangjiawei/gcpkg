-- chromium-mojo-system -- fine-grained atomic Chromium component (//mojo/public/cpp/system:system).
return {
    name = "chromium/mojo/system",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic Mojo C++ handle/trap/watcher system API",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/mojo/core" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//mojo/public/cpp/system:system",
            header_dirs = { "mojo/public/cpp/system" },
            lib_names = { "mojo_public_system_cpp" },
        })
    end,
}
