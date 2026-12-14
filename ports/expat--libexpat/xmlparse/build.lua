local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "xmlparse",
        lib_name = "expat_xmlparse",
        cmake_package = "expat_xmlparse",
        cmake_target = "xmlparse",
        pc_name = "expat-xmlparse",
        pc_description = "Atomic Expat streaming XML parser core",
        sources = { "lib/xmlparse.c" },
        deps = {
            { id = "ports/expat--libexpat/xmltok",  lib = "expat_xmltok",  cmake_package = "expat_xmltok",  cmake_target = "expat::xmltok",  pc_name = "expat-xmltok" },
            { id = "ports/expat--libexpat/xmlrole", lib = "expat_xmlrole", cmake_package = "expat_xmlrole", cmake_target = "expat::xmlrole", pc_name = "expat-xmlrole" },
        },
    }),
}
