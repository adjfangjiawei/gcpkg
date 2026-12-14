local common = load_local("../_common.lua")
return common.atom { atom_name = "tar-list", lib_name = "tar_list", cmake_package = "gnu_tar_list", cmake_target = "GNUTar::list" }
