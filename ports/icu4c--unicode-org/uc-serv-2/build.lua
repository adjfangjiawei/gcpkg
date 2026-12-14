local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-serv-2",
        component = "common",
        lib_name = "icu_uc_serv_2",
        sources = { "common/servrbf.cpp", "common/servslkf.cpp" },
        cmake_package = "ICUUcServ2",
        cmake_target = "ICU::uc_serv_2",
        pc_name = "icu-uc-serv-2",
        description = "Atomic ICU4C Common unit uc-serv-2",
    }),
}
