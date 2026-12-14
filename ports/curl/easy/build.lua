local common = load_local("../_common.lua")
return common.atom { atom_name = "easy", lib_name = "curl_easy", cmake_package = "curl_easy", cmake_target = "CURL::easy", pc_name = "curl_easy", description = "curl atomic easy handle lifecycle" }
