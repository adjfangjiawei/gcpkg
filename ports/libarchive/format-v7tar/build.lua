local common = load_local("../_common.lua")
return common.atom { atom_name = "format-v7tar", lib_name = "la_format_v7tar", cmake_package = "libarchive_format_v7tar", cmake_target = "LibArchive::format_v7tar", pc_name = "libarchive_format_v7tar", description = "libarchive atomic V7 TAR writer" }
