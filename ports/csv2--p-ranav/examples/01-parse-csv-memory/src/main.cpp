#include <cassert>
#include <csv2/reader.hpp>
#include <iostream>
#include <string>
int main() {
    csv2::Reader<csv2::delimiter<','>, csv2::quote_character<'"'>, csv2::first_row_is_header<true>> csv;
    const std::string data = "name,score\nalice,95\nbob,88\n";
    assert(csv.parse(data));
    size_t rows = 0;
    for (const auto row : csv) {
        if (row.length() > 0) ++rows;
    }
    assert(rows == 2);
    std::cout << "csv2 parsed " << rows << " data rows\n";
    return 0;
}
