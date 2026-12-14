local common = load_local("../_common.lua")
return common.atom { atom_name = "vauth-digest", lib_name = "curl_vauth_digest", cmake_package = "curl_vauth_digest", cmake_target = "CURL::vauth_digest", pc_name = "curl_vauth_digest", description = "curl atomic Digest authentication" }
