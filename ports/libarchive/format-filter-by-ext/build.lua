local common = load_local("../_common.lua")
return common.atom { atom_name = "format-filter-by-ext", lib_name = "la_format_filter_by_ext", cmake_package = "libarchive_format_filter_by_ext", cmake_target = "LibArchive::format_filter_by_ext", pc_name = "libarchive_format_filter_by_ext", description = "libarchive atomic format+filter-by-extension selector" }
