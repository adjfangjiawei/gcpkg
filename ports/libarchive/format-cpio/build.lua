local common = load_local("../_common.lua")
return common.atom { atom_name = "format-cpio", lib_name = "la_format_cpio", cmake_package = "libarchive_format_cpio", cmake_target = "LibArchive::format_cpio", pc_name = "libarchive_format_cpio", description = "libarchive atomic CPIO reader/writer" }
