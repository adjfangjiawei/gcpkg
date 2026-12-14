local common = load_local("../_common.lua")
return common.atom { atom_name = "format-gnutar", lib_name = "la_format_gnutar", cmake_package = "libarchive_format_gnutar", cmake_target = "LibArchive::format_gnutar", pc_name = "libarchive_format_gnutar", description = "libarchive atomic GNU TAR writer" }
