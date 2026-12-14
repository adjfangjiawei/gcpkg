local common = load_local("../_common.lua")
return common.atom { atom_name = "entry", lib_name = "la_entry", cmake_package = "libarchive_entry", cmake_target = "LibArchive::entry", pc_name = "libarchive_entry", description = "libarchive atomic entry metadata engine" }
