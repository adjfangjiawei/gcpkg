local common = load_local("../_common.lua")
return common.atom { atom_name = "pch", lib_name = "patch_pch", cmake_package = "gnu_patch_pch", cmake_target = "GNUPatch::pch" }
