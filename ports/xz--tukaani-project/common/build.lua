local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "common",
        lib_name = "lzma_common",
        cmake_package = "xz_common",
        cmake_target = "common",
        pc_name = "liblzma-common",
        pc_description = "Atomic shared tuklib runtime utilities for XZ",
        sources = {
            "src/common/tuklib_cpucores.c",
            "src/common/tuklib_exit.c",
            "src/common/tuklib_mbstr_fw.c",
            "src/common/tuklib_mbstr_nonprint.c",
            "src/common/tuklib_mbstr_width.c",
            "src/common/tuklib_mbstr_wrap.c",
            "src/common/tuklib_open_stdxxx.c",
            "src/common/tuklib_physmem.c",
            "src/common/tuklib_progname.c",
        },
    }),
}
