local common = load_local("../_common.lua")
return common.atom { atom_name = "cfilters", lib_name = "curl_cfilters", cmake_package = "curl_cfilters", cmake_target = "CURL::cfilters", pc_name = "curl_cfilters", description = "curl atomic connection filters and socket transport" }
