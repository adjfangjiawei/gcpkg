#include <gmpxx.h>
#include <iostream>

int main() {
    mpq_class a(1, 3), b(1, 6);
    mpq_class c = a + b;
    c.canonicalize();
    if (c != mpq_class(1, 2)) return 1;
    std::cout << "gmpxx rational OK: 1/3 + 1/6 = " << c << "\n";
    return 0;
}
