local common = load_local("../_common.lua")
return common.atom { atom_name = "filter-gzip", lib_name = "la_filter_gzip", cmake_package = "libarchive_filter_gzip", cmake_target = "LibArchive::filter_gzip", pc_name = "libarchive_filter_gzip", description = "libarchive atomic gzip filter" }
