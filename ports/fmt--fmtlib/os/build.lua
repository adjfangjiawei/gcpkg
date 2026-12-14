local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_unit({
        lib_name = "fmt_os",
        src_file = "src/os.cc",
        cmake_package = "fmtOs",
        cmake_target = "fmt::os",
        pc_name = "fmt-os",
        description = "{fmt} OS file/pipe formatting atom",
    }),
}
