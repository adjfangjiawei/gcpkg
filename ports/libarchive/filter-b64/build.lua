local common = load_local("../_common.lua")
return common.atom { atom_name = "filter-b64", lib_name = "la_filter_b64", cmake_package = "libarchive_filter_b64", cmake_target = "LibArchive::filter_b64", pc_name = "libarchive_filter_b64", description = "libarchive atomic Base64 write filter" }
