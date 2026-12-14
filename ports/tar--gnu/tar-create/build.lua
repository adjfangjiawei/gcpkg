local common = load_local("../_common.lua")
return common.atom { atom_name = "tar-create", lib_name = "tar_create", cmake_package = "gnu_tar_create", cmake_target = "GNUTar::create" }
