local common = load_local("../_common.lua")
return common.atom { atom_name = "filter-lzop", lib_name = "la_filter_lzop", cmake_package = "libarchive_filter_lzop", cmake_target = "LibArchive::filter_lzop", pc_name = "libarchive_filter_lzop", description = "libarchive atomic LZOP filter" }
