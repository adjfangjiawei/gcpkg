local common = load_local("../_common.lua")
return common.atom { atom_name = "filter-lrzip", lib_name = "la_filter_lrzip", cmake_package = "libarchive_filter_lrzip", cmake_target = "LibArchive::filter_lrzip", pc_name = "libarchive_filter_lrzip", description = "libarchive atomic LRZIP filter" }
