local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-norm-1",
        component = "common",
        lib_name = "icu_uc_norm_1",
        sources = { "common/caniter.cpp", "common/filterednormalizer2.cpp", "common/loadednormalizer2impl.cpp", "common/normalizer2.cpp", "common/normalizer2impl.cpp" },
        cmake_package = "ICUUcNorm1",
        cmake_target = "ICU::uc_norm_1",
        pc_name = "icu-uc-norm-1",
        description = "Atomic ICU4C Common unit uc-norm-1",
    }),
}
