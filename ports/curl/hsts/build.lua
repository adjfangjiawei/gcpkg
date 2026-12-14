local common = load_local("../_common.lua")
return common.atom { atom_name = "hsts", lib_name = "curl_hsts", cmake_package = "curl_hsts", cmake_target = "CURL::hsts", pc_name = "curl_hsts", description = "curl atomic HSTS cache engine" }
