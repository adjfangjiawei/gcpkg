local common = load_local("../_common.lua")
return {
    resolve_inputs = function(ctx) return common.resolve_inputs(ctx) end,
    build = function(ctx)
        return common.build_lib(ctx, {
            lib_name = "brotlicommon",
            cmake_target = "brotli::common",
            src_glob = "c/common/*.c",
            headers = {
                "c/include/brotli/types.h",
                "c/include/brotli/port.h",
                "c/include/brotli/shared_dictionary.h",
            },
            needs_common = false,
            description = "Brotli common dictionary library",
        })
    end,
}
