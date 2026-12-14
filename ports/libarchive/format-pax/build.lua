local common = load_local("../_common.lua")
return common.atom { atom_name = "format-pax", lib_name = "la_format_pax", cmake_package = "libarchive_format_pax", cmake_target = "LibArchive::format_pax", pc_name = "libarchive_format_pax", description = "libarchive atomic PAX TAR writer" }
