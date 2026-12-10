#include <leveldb/db.h>
#include <cstdio>
#include <string>

int main() {
    const std::string path = "/tmp/gcpkg_leveldb_iter_ex";
    leveldb::DestroyDB(path, leveldb::Options());
    leveldb::Options opts;
    opts.create_if_missing = true;
    leveldb::DB *db = nullptr;
    if (!leveldb::DB::Open(opts, path, &db).ok()) return 1;

    db->Put(leveldb::WriteOptions(), "k1", "v1");
    db->Put(leveldb::WriteOptions(), "k2", "v2");
    const leveldb::Snapshot *snap = db->GetSnapshot();
    db->Put(leveldb::WriteOptions(), "k3", "v3");

    leveldb::ReadOptions ro;
    ro.snapshot = snap;
    leveldb::Iterator *it = db->NewIterator(ro);
    int count = 0;
    for (it->SeekToFirst(); it->Valid(); it->Next()) ++count;
    std::printf("snapshot entries=%d\n", count);
    delete it;
    db->ReleaseSnapshot(snap);
    delete db;
    leveldb::DestroyDB(path, leveldb::Options());
    return count == 2 ? 0 : 2;
}
