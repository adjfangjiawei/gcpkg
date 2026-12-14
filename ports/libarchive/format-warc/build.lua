local common = load_local("../_common.lua")
return common.atom { atom_name = "format-warc", lib_name = "la_format_warc", cmake_package = "libarchive_format_warc", cmake_target = "LibArchive::format_warc", pc_name = "libarchive_format_warc", description = "libarchive atomic WARC reader/writer" }
