#include <soci/soci.h>
#include <soci/empty/soci-empty.h>
#include <soci/sqlite3/soci-sqlite3.h>
#include <cstdio>

int main() {
    soci::session empty_sql(soci::empty, "");
    soci::session sql(soci::sqlite3, ":memory:");
    sql << "create table t(v integer)";
    sql << "insert into t values(99)";
    int v = 0;
    sql << "select v from t", soci::into(v);
    std::printf("soci umbrella v=%d\n", v);
    return v == 99 ? 0 : 1;
}
