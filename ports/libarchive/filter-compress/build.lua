local common = load_local("../_common.lua")
return common.atom { atom_name = "filter-compress", lib_name = "la_filter_compress", cmake_package = "libarchive_filter_compress", cmake_target = "LibArchive::filter_compress", pc_name = "libarchive_filter_compress", description = "libarchive atomic LZW .Z compress filter" }
