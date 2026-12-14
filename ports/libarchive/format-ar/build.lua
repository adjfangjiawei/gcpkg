local common = load_local("../_common.lua")
return common.atom { atom_name = "format-ar", lib_name = "la_format_ar", cmake_package = "libarchive_format_ar", cmake_target = "LibArchive::format_ar", pc_name = "libarchive_format_ar", description = "libarchive atomic AR reader/writer" }
