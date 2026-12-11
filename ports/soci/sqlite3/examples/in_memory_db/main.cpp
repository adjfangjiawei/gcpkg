#include <soci/soci.h>
#include <soci/sqlite3/soci-sqlite3.h>
#include <cstdio>
#include <string>

int main() {
    soci::session sql(soci::sqlite3, ":memory:");
    sql << "create table items(id integer, name text)";
    sql << "insert into items values(1, 'gcpkg')";
    std::string name;
    sql << "select name from items where id = 1", soci::into(name);
    std::printf("soci-sqlite3 queried name=%s\n", name.c_str());
    return name == "gcpkg" ? 0 : 1;
}
