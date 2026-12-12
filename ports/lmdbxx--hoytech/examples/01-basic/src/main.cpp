#include <lmdb++.h>
#include <cassert>
#include <filesystem>
#include <iostream>
#include <string_view>

int main() {
    namespace fs = std::filesystem;
    fs::path db_dir = fs::temp_directory_path() / "gcpkg_lmdbxx_demo";
    fs::remove_all(db_dir);
    fs::create_directories(db_dir);

    {
        auto env = lmdb::env::create();
        env.set_mapsize(1UL * 1024UL * 1024UL);
        env.open(db_dir.c_str(), 0, 0664);

        /* Write transaction */
        {
            auto wtxn = lmdb::txn::begin(env);
            auto dbi = lmdb::dbi::open(wtxn, nullptr);
            assert(dbi.put(wtxn, "tool", "gcpkg"));
            assert(dbi.put(wtxn, "mode", "atomic"));
            wtxn.commit();
        }

        /* Read-only transaction */
        {
            auto rtxn = lmdb::txn::begin(env, nullptr, MDB_RDONLY);
            auto dbi = lmdb::dbi::open(rtxn, nullptr);
            std::string_view val;
            assert(dbi.get(rtxn, "tool", val) && val == "gcpkg");
            assert(dbi.get(rtxn, "mode", val) && val == "atomic");
            assert(!dbi.get(rtxn, "missing", val));
            rtxn.abort();
        }
    }

    fs::remove_all(db_dir);
    std::cout << "lmdbxx write/commit/read B+ tree transaction OK\n";
    return 0;
}
