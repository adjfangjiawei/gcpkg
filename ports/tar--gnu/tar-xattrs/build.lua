local common = load_local("../_common.lua")
return common.atom { atom_name = "tar-xattrs", lib_name = "tar_xattrs", cmake_package = "gnu_tar_xattrs", cmake_target = "GNUTar::xattrs" }
