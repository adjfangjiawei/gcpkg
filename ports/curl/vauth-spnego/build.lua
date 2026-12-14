local common = load_local("../_common.lua")
return common.atom { atom_name = "vauth-spnego", lib_name = "curl_vauth_spnego", cmake_package = "curl_vauth_spnego", cmake_target = "CURL::vauth_spnego", pc_name = "curl_vauth_spnego", description = "curl atomic SPNEGO/Kerberos/GSS-API authentication" }
