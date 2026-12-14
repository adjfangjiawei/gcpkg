local common = load_local("../_common.lua")
return common.atom { atom_name = "format-empty", lib_name = "la_format_empty", cmake_package = "libarchive_format_empty", cmake_target = "LibArchive::format_empty", pc_name = "libarchive_format_empty", description = "libarchive atomic empty-file format reader" }
