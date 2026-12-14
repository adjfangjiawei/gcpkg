local common = load_local("../_common.lua")
return common.atom {
    atom_name = "parsedate",
    lib_name = "curl_parsedate",
    cmake_package = "curl_parsedate",
    cmake_target = "CURL::parsedate",
    pc_name = "curl_parsedate",
    description = "curl atomic RFC date parser",
}
