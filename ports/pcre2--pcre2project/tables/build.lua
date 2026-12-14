local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "tables",
        lib_name_fmt = "pcre2_tables_%d",
        cmake_package_fmt = "pcre2_tables_%d",
        cmake_target_fmt = "tables_%d",
        pc_name_fmt = "libpcre2-tables-%d",
        pc_description = "Atomic PCRE2 character and Unicode property tables",
        sources = {
            "GENERATED_CHARTABLES",
            "src/pcre2_tables.c",
            "src/pcre2_ucd.c",
            "src/pcre2_ucptables.c",
            "src/pcre2_script_run.c",
        },
        optional_sources = { ["src/pcre2_ucptables.c"] = true },
    }),
}
