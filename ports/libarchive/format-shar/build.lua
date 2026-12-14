local common = load_local("../_common.lua")
return common.atom { atom_name = "format-shar", lib_name = "la_format_shar", cmake_package = "libarchive_format_shar", cmake_target = "LibArchive::format_shar", pc_name = "libarchive_format_shar", description = "libarchive atomic shar writer" }
