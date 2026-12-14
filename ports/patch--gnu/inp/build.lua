local common = load_local("../_common.lua")
return common.atom { atom_name = "inp", lib_name = "patch_inp", cmake_package = "gnu_patch_inp", cmake_target = "GNUPatch::inp" }
