local common = load_local("../_common.lua")
return common.atom { atom_name = "filter-bzip2", lib_name = "la_filter_bzip2", cmake_package = "libarchive_filter_bzip2", cmake_target = "LibArchive::filter_bzip2", pc_name = "libarchive_filter_bzip2", description = "libarchive atomic bzip2 filter" }
