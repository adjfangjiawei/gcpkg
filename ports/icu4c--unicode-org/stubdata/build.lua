local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "stubdata",
        component = "stubdata",
        lib_name = "icudata",
        sources = { "stubdata/stubdata.cpp" },
        cmake_package = "ICUData",
        cmake_target = "ICU::data",
        pc_name = "icu-data",
        description = "Atomic ICU4C stubdata library (libicudata)",
    }),
}
