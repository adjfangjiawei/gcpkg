local common = load_local("../_common.lua")
return common.atom { atom_name = "format-tar", lib_name = "la_format_tar", cmake_package = "libarchive_format_tar", cmake_target = "LibArchive::format_tar", pc_name = "libarchive_format_tar", description = "libarchive atomic TAR reader" }
