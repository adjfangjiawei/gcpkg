local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-serv-1",
        component = "common",
        lib_name = "icu_uc_serv_1",
        sources = { "common/serv.cpp", "common/servlk.cpp", "common/servlkf.cpp", "common/servls.cpp", "common/servnotf.cpp" },
        cmake_package = "ICUUcServ1",
        cmake_target = "ICU::uc_serv_1",
        pc_name = "icu-uc-serv-1",
        description = "Atomic ICU4C Common unit uc-serv-1",
    }),
}
