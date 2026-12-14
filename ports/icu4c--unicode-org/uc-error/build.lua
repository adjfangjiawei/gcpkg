local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-error",
        component = "common",
        lib_name = "icu_uc_error",
        sources = { "common/errorcode.cpp", "common/icudataver.cpp", "common/icuplug.cpp", "common/umath.cpp", "common/utypes.cpp" },
        cmake_package = "ICUUcError",
        cmake_target = "ICU::uc_error",
        pc_name = "icu-uc-error",
        description = "Atomic ICU4C Common unit uc-error",
    }),
}
