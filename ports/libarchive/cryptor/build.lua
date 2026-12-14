local common = load_local("../_common.lua")
return common.atom { atom_name = "cryptor", lib_name = "la_cryptor", cmake_package = "libarchive_cryptor", cmake_target = "LibArchive::cryptor", pc_name = "libarchive_cryptor", description = "libarchive atomic crypto/digest/HMAC/random subsystem" }
