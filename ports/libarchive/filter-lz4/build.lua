local common = load_local("../_common.lua")
return common.atom { atom_name = "filter-lz4", lib_name = "la_filter_lz4", cmake_package = "libarchive_filter_lz4", cmake_target = "LibArchive::filter_lz4", pc_name = "libarchive_filter_lz4", description = "libarchive atomic LZ4 filter (bridged to ports/xxhash--cyan4973/xxh32)" }
