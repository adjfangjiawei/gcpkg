local common = load_local("../_common.lua")
return common.atom { atom_name = "format-xar", lib_name = "la_format_xar", cmake_package = "libarchive_format_xar", cmake_target = "LibArchive::format_xar", pc_name = "libarchive_format_xar", description = "libarchive atomic XAR reader/writer" }
