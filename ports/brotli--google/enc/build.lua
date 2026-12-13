local common = load_local("../_common.lua")
return {
    build = function(ctx)
        return common.build_lib(ctx, {
            lib_name = "brotlienc",
            cmake_target = "brotli::enc",
            src_glob = "c/enc/*.c",
            headers = { "c/include/brotli/encode.h" },
            needs_common = true,
            description = "Brotli encoder library",
        })
    end,
}
