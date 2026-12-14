local common = load_local("../_common.lua")
return common.atom { atom_name = "format-cab", lib_name = "la_format_cab", cmake_package = "libarchive_format_cab", cmake_target = "LibArchive::format_cab", pc_name = "libarchive_format_cab", description = "libarchive atomic CAB reader" }
