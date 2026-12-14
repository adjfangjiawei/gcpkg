local common = load_local("../_common.lua")
return common.atom { atom_name = "io", lib_name = "la_io", cmake_package = "libarchive_io", cmake_target = "LibArchive::io", pc_name = "libarchive_io", description = "libarchive atomic streaming read/write I/O pipeline" }
