#include <leveldb/db.h>
#include <leveldb/write_batch.h>
#include <cstdio>
#include <string>

int main() {
    const std::string path = "/tmp/gcpkg_leveldb_kv_ex";
    leveldb::DestroyDB(path, leveldb::Options());
    leveldb::Options opts;
    opts.create_if_missing = true;
    leveldb::DB *db = nullptr;
    if (!leveldb::DB::Open(opts, path, &db).ok()) return 1;

    leveldb::WriteBatch batch;
    batch.Put("alpha", "100");
    batch.Put("beta", "200");
    if (!db->Write(leveldb::WriteOptions(), &batch).ok()) return 2;

    std::string val;
    if (!db->Get(leveldb::ReadOptions(), "beta", &val).ok() || val != "200") return 3;
    db->Delete(leveldb::WriteOptions(), "alpha");
    std::printf("leveldb beta=%s\n", val.c_str());
    delete db;
    leveldb::DestroyDB(path, leveldb::Options());
    return 0;
}
