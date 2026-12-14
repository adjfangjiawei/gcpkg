local common = load_local("../_common.lua")
return common.atom { atom_name = "filter-rpm", lib_name = "la_filter_rpm", cmake_package = "libarchive_filter_rpm", cmake_target = "LibArchive::filter_rpm", pc_name = "libarchive_filter_rpm", description = "libarchive atomic RPM read filter" }
