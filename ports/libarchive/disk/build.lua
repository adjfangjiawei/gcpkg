local common = load_local("../_common.lua")
return common.atom { atom_name = "disk", lib_name = "la_disk", cmake_package = "libarchive_disk", cmake_target = "LibArchive::disk", pc_name = "libarchive_disk", description = "libarchive atomic filesystem read/write disk engine" }
