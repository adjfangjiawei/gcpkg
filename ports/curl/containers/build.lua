local common = load_local("../_common.lua")
return common.atom {
    atom_name = "containers",
    lib_name = "curl_containers",
    cmake_package = "curl_containers",
    cmake_target = "CURL::containers",
    pc_name = "curl_containers",
    description = "curl atomic containers (hash, llist, slist, splay, bufq, bufref, dynhds)",
}
