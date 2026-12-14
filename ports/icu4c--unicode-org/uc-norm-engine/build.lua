local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-norm-engine",
        component = "common",
        lib_name = "icu_uc_norm_engine",
        sources = { "common/caniter.cpp", "common/filterednormalizer2.cpp", "common/loadednormalizer2impl.cpp", "common/normalizer2.cpp", "common/normalizer2impl.cpp" },
        cmake_package = "ICUUcNormEngine",
        cmake_target = "ICU::uc_norm_engine",
        pc_name = "icu-uc-norm-1",
        description = "Atomic ICU4C Common unit uc-norm-engine",
    }),
}
