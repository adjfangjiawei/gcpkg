local common = load_local("../_common.lua")
return common.atom { atom_name = "filter-xz", lib_name = "la_filter_xz", cmake_package = "libarchive_filter_xz", cmake_target = "LibArchive::filter_xz", pc_name = "libarchive_filter_xz", description = "libarchive atomic xz/lzma/lzip filter" }
