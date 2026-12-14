local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_unit({
        lib_name = "fmt_format",
        src_file = "src/format.cc",
        cmake_package = "fmtFormat",
        cmake_target = "fmt::format",
        pc_name = "fmt-format",
        description = "{fmt} core formatting engine atom",
    }),
}
