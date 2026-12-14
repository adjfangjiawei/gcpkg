local common = load_local("../_common.lua")
return common.atom {
    atom_name = "curlx",
    lib_name = "curl_curlx",
    cmake_package = "curl_curlx",
    cmake_target = "CURL::curlx",
    pc_name = "curl_curlx",
    description = "curl atomic shared internal utilities (curlx)",
}
