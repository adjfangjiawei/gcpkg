local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-serv-core",
        component = "common",
        lib_name = "icu_uc_serv_core",
        sources = { "common/serv.cpp", "common/servlk.cpp", "common/servlkf.cpp", "common/servls.cpp", "common/servnotf.cpp" },
        cmake_package = "ICUUcServCore",
        cmake_target = "ICU::uc_serv_core",
        pc_name = "icu-uc-serv-1",
        description = "Atomic ICU4C Common unit uc-serv-core",
    }),
}
