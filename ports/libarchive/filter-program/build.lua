local common = load_local("../_common.lua")
return common.atom { atom_name = "filter-program", lib_name = "la_filter_program", cmake_package = "libarchive_filter_program", cmake_target = "LibArchive::filter_program", pc_name = "libarchive_filter_program", description = "libarchive atomic external program filter pipeline" }
