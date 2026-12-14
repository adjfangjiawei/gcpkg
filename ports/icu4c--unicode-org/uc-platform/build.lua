local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-platform",
        component = "common",
        lib_name = "icu_uc_platform",
        sources = { "common/putil.cpp", "common/umapfile.cpp", "common/umutex.cpp", "common/utrace.cpp", "common/wintz.cpp" },
        cmake_package = "ICUUcPlatform",
        cmake_target = "ICU::uc_platform",
        pc_name = "icu-uc-platform",
        description = "Atomic ICU4C Common unit uc-platform",
    }),
}
