local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        lib_name = "simdjson_dispatch",
        unit_cpp = "implementation.cpp",
        with_generic_deps = true,
        cmake_package = "simdjsonDispatch",
        cmake_target = "simdjson::dispatch",
        description = "simdjson runtime CPU dispatcher atom",
    }),
}
