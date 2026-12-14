local common = load_local("../_common.lua")
return common.atom { atom_name = "proto-ldap", lib_name = "curl_proto_ldap", cmake_package = "curl_proto_ldap", cmake_target = "CURL::proto_ldap", pc_name = "curl_proto_ldap", description = "curl atomic LDAP/LDAPS protocol" }
