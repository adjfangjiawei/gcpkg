#include <duckdb.hpp>
#include <iostream>

int main() {
    duckdb::DuckDB db(nullptr);
    duckdb::Connection con(db);
    auto r = con.Query("SELECT range, range * range AS sq FROM range(1, 6)");
    if (r->HasError() || r->RowCount() != 5) return 1;
    std::cout << "duckdb C++ API OK: rows=" << r->RowCount()
              << " last_sq=" << r->GetValue(1, 4).ToString() << "\n";
    return 0;
}
