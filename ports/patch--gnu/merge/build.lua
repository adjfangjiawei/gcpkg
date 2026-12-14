local common = load_local("../_common.lua")
return common.atom { atom_name = "merge", lib_name = "patch_merge", cmake_package = "gnu_patch_merge", cmake_target = "GNUPatch::merge" }
