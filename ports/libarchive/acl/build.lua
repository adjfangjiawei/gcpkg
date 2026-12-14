local common = load_local("../_common.lua")
return common.atom { atom_name = "acl", lib_name = "la_acl", cmake_package = "libarchive_acl", cmake_target = "LibArchive::acl", pc_name = "libarchive_acl", description = "libarchive atomic ACL subsystem" }
