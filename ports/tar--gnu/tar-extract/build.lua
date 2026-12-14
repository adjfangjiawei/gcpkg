local common = load_local("../_common.lua")
return common.atom { atom_name = "tar-extract", lib_name = "tar_extract", cmake_package = "gnu_tar_extract", cmake_target = "GNUTar::extract" }
