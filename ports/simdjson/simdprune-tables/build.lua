local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        lib_name = "simdjson_simdprune_tables",
        unit_cpp = "internal/simdprune_tables.cpp",
        cmake_package = "simdjsonSimdpruneTables",
        cmake_target = "simdjson::simdprune_tables",
        description = "simdjson SIMD prune tables atom",
    }),
}
