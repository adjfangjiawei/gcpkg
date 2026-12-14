local common = load_local("../_common.lua")
return common.atom { atom_name = "format-iso9660", lib_name = "la_format_iso9660", cmake_package = "libarchive_format_iso9660", cmake_target = "LibArchive::format_iso9660", pc_name = "libarchive_format_iso9660", description = "libarchive atomic ISO 9660 reader/writer" }
