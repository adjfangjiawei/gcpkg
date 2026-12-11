-- chromium-base-partition-alloc -- fine-grained atomic Chromium component (//base/allocator/partition_allocator/src/partition_alloc:partition_alloc).
return {
    name = "chromium/base/partition-alloc",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic PartitionAlloc security-hardened high-speed allocator",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//base/allocator/partition_allocator/src/partition_alloc:partition_alloc",
            header_dirs = { "base/allocator/partition_allocator/src/partition_alloc" },
            lib_names = { "partition_alloc" },
        })
    end,
}
