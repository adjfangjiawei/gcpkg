local common = load_local("../_common.lua")
return common.atom { atom_name = "filter-zstd", lib_name = "la_filter_zstd", cmake_package = "libarchive_filter_zstd", cmake_target = "LibArchive::filter_zstd", pc_name = "libarchive_filter_zstd", description = "libarchive atomic zstd filter" }
