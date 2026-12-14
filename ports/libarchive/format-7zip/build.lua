local common = load_local("../_common.lua")
return common.atom { atom_name = "format-7zip", lib_name = "la_format_7zip", cmake_package = "libarchive_format_7zip", cmake_target = "LibArchive::format_7zip", pc_name = "libarchive_format_7zip", description = "libarchive atomic 7-Zip reader/writer" }
