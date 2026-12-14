local common = load_local("../_common.lua")
return common.atom { atom_name = "format-lha", lib_name = "la_format_lha", cmake_package = "libarchive_format_lha", cmake_target = "LibArchive::format_lha", pc_name = "libarchive_format_lha", description = "libarchive atomic LHA reader" }
