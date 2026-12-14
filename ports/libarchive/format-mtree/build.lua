local common = load_local("../_common.lua")
return common.atom { atom_name = "format-mtree", lib_name = "la_format_mtree", cmake_package = "libarchive_format_mtree", cmake_target = "LibArchive::format_mtree", pc_name = "libarchive_format_mtree", description = "libarchive atomic mtree reader/writer" }
