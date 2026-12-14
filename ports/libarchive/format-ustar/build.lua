local common = load_local("../_common.lua")
return common.atom { atom_name = "format-ustar", lib_name = "la_format_ustar", cmake_package = "libarchive_format_ustar", cmake_target = "LibArchive::format_ustar", pc_name = "libarchive_format_ustar", description = "libarchive atomic ustar TAR writer" }
