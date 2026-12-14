local common = load_local("../_common.lua")
return {
    resolve_inputs = function(ctx) return common.resolve_inputs(ctx) end,
    build = function(ctx)
        return common.build_lib(ctx, {
            lib_name = "brotlidec",
            cmake_target = "brotli::dec",
            src_glob = "c/dec/*.c",
            headers = { "c/include/brotli/decode.h" },
            needs_common = true,
            description = "Brotli decoder library",
        })
    end,
}
