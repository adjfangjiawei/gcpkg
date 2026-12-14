local common = load_local("../_common.lua")
return common.atom { atom_name = "filter-uu", lib_name = "la_filter_uu", cmake_package = "libarchive_filter_uu", cmake_target = "LibArchive::filter_uu", pc_name = "libarchive_filter_uu", description = "libarchive atomic uuencode/uudecode filter" }
