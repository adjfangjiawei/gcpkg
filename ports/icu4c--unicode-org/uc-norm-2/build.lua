local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-norm-2",
        component = "common",
        lib_name = "icu_uc_norm_2",
        sources = { "common/normlzr.cpp", "common/unorm.cpp", "common/unormcmp.cpp" },
        cmake_package = "ICUUcNorm2",
        cmake_target = "ICU::uc_norm_2",
        pc_name = "icu-uc-norm-2",
        description = "Atomic ICU4C Common unit uc-norm-2",
    }),
}
