-- Pure build procedure for chromium/base/partition-alloc (//base/allocator/partition_allocator/src/partition_alloc:partition_alloc; all static metadata lives in features.yaml).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//base/allocator/partition_allocator/src/partition_alloc:partition_alloc",
            header_dirs = { "base/allocator/partition_allocator/src/partition_alloc" },
            lib_names = { "partition_alloc" },
        })
    end,
}
