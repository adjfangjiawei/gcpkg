local common = load_local("../_common.lua")
return common.atom { atom_name = "format-zip", lib_name = "la_format_zip", cmake_package = "libarchive_format_zip", cmake_target = "LibArchive::format_zip", pc_name = "libarchive_format_zip", description = "libarchive atomic ZIP reader/writer" }
