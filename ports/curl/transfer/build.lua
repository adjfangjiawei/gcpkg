local common = load_local("../_common.lua")
return common.atom { atom_name = "transfer", lib_name = "curl_transfer", cmake_package = "curl_transfer", cmake_target = "CURL::transfer", pc_name = "curl_transfer", description = "curl atomic transfer engine and multi event loop" }
