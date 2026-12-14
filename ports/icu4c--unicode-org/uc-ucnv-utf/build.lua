local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-ucnv-utf",
        component = "common",
        lib_name = "icu_uc_ucnv_utf",
        sources = { "common/ucnv_set.cpp", "common/ucnv_u16.cpp", "common/ucnv_u32.cpp", "common/ucnv_u7.cpp", "common/ucnv_u8.cpp" },
        cmake_package = "ICUUcUcnvUtf",
        cmake_target = "ICU::uc_ucnv_utf",
        pc_name = "icu-uc-ucnv-3",
        description = "Atomic ICU4C Common unit uc-ucnv-utf",
    }),
}
