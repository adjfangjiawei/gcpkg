local common = load_local("../_common.lua")
return common.atom { atom_name = "vauth-oauth2", lib_name = "curl_vauth_oauth2", cmake_package = "curl_vauth_oauth2", cmake_target = "CURL::vauth_oauth2", pc_name = "curl_vauth_oauth2", description = "curl atomic OAuth 2.0 Bearer authentication" }
