local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-bytestream",
        component = "common",
        lib_name = "icu_uc_bytestream",
        sources = { "common/appendable.cpp", "common/bytesinkutil.cpp", "common/bytestream.cpp", "common/charstr.cpp", "common/stringpiece.cpp" },
        cmake_package = "ICUUcBytestream",
        cmake_target = "ICU::uc_bytestream",
        pc_name = "icu-uc-bytestream",
        description = "Atomic ICU4C Common unit uc-bytestream",
    }),
}
