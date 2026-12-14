local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-ucnv-mbcs",
        component = "common",
        lib_name = "icu_uc_ucnv_mbcs",
        sources = { "common/ucnvmbcs.cpp", "common/ucnvscsu.cpp", "common/ucnvsel.cpp" },
        cmake_package = "ICUUcUcnvMbcs",
        cmake_target = "ICU::uc_ucnv_mbcs",
        pc_name = "icu-uc-ucnv-5",
        description = "Atomic ICU4C Common unit uc-ucnv-mbcs",
    }),
}
