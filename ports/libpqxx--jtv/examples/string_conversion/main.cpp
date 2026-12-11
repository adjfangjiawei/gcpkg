#include <pqxx/strconv>
#include <pqxx/version>
#include <cstdio>
#include <string>

int main() {
    std::string s = pqxx::to_string(42);
    int n = pqxx::from_string<int>(s);
    std::printf("libpqxx %s roundtrip=%d\n", PQXX_VERSION, n);
    return n == 42 ? 0 : 1;
}
