local common = load_local("../_common.lua")
return common.atom { atom_name = "vauth-basic", lib_name = "curl_vauth_basic", cmake_package = "curl_vauth_basic", cmake_target = "CURL::vauth_basic", pc_name = "curl_vauth_basic", description = "curl atomic cleartext/CRAM authentication" }
