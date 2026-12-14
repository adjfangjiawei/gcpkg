local common = load_local("../_common.lua")
return common.atom { atom_name = "format-rar", lib_name = "la_format_rar", cmake_package = "libarchive_format_rar", cmake_target = "LibArchive::format_rar", pc_name = "libarchive_format_rar", description = "libarchive atomic RAR v1-v4 reader" }
