local common = load_local("../_common.lua")
return common.atom { atom_name = "vauth-ntlm", lib_name = "curl_vauth_ntlm", cmake_package = "curl_vauth_ntlm", cmake_target = "CURL::vauth_ntlm", pc_name = "curl_vauth_ntlm", description = "curl atomic NTLM authentication" }
