local common = load_local("../_common.lua")
return common.atom { atom_name = "tar-sparse", lib_name = "tar_sparse", cmake_package = "gnu_tar_sparse", cmake_target = "GNUTar::sparse" }
