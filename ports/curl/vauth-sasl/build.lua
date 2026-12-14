local common = load_local("../_common.lua")
return common.atom { atom_name = "vauth-sasl", lib_name = "curl_vauth_sasl", cmake_package = "curl_vauth_sasl", cmake_target = "CURL::vauth_sasl", pc_name = "curl_vauth_sasl", description = "curl atomic SASL authentication" }
