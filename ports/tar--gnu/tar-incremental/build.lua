local common = load_local("../_common.lua")
return common.atom { atom_name = "tar-incremental", lib_name = "tar_incremental", cmake_package = "gnu_tar_incremental", cmake_target = "GNUTar::incremental" }
