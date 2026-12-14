local common = load_local("../_common.lua")
return common.atom { atom_name = "format-raw", lib_name = "la_format_raw", cmake_package = "libarchive_format_raw", cmake_target = "LibArchive::format_raw", pc_name = "libarchive_format_raw", description = "libarchive atomic raw stream reader/writer" }
