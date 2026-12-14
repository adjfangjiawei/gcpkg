local common = load_local("../_common.lua")
return common.atom { atom_name = "base", lib_name = "la_base", cmake_package = "libarchive_base", cmake_target = "LibArchive::base", pc_name = "libarchive_base", description = "libarchive atomic core runtime" }
