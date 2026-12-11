-- chromium-components-discardable-memory -- fine-grained atomic Chromium component (//components/discardable_memory:discardable_memory).
return {
    name = "chromium/components/discardable-memory",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/discardable_memory: Cross-process purgeable shared memory allocator",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/base/memory" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/discardable_memory:discardable_memory",
            header_dirs = { "components/discardable_memory" },
            lib_names = { "discardable_memory" },
        })
    end,
}
