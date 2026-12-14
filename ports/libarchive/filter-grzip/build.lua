local common = load_local("../_common.lua")
return common.atom { atom_name = "filter-grzip", lib_name = "la_filter_grzip", cmake_package = "libarchive_filter_grzip", cmake_target = "LibArchive::filter_grzip", pc_name = "libarchive_filter_grzip", description = "libarchive atomic GRZIP filter" }
