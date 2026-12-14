local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "xmlrole",
        lib_name = "expat_xmlrole",
        cmake_package = "expat_xmlrole",
        cmake_target = "xmlrole",
        pc_name = "expat-xmlrole",
        pc_description = "Atomic Expat DTD/prolog grammar role machine",
        sources = { "lib/xmlrole.c" },
        deps = {
            { id = "ports/expat--libexpat/xmltok", lib = "expat_xmltok", cmake_package = "expat_xmltok", cmake_target = "expat::xmltok", pc_name = "expat-xmltok" },
        },
    }),
}
