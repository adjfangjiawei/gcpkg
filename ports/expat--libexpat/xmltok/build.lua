local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "xmltok",
        lib_name = "expat_xmltok",
        cmake_package = "expat_xmltok",
        cmake_target = "xmltok",
        pc_name = "expat-xmltok",
        pc_description = "Atomic Expat UTF-8/UTF-16/ASCII XML tokenizer",
        sources = { "lib/xmltok.c" },
    }),
}
