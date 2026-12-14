local common = load_local("../_common.lua")
return common.atom { atom_name = "format-rar5", lib_name = "la_format_rar5", cmake_package = "libarchive_format_rar5", cmake_target = "LibArchive::format_rar5", pc_name = "libarchive_format_rar5", description = "libarchive atomic RAR5 reader (links ports/libb2--blake2/blake2sp)" }
