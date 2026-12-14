local common = load_local("../_common.lua")
return common.atom { atom_name = "util", lib_name = "patch_util", cmake_package = "gnu_patch_util", cmake_target = "GNUPatch::util" }
