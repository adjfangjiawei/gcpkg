#include <cassert>
#include <cmath>
#include <double-conversion/double-to-string.h>
#include <double-conversion/string-to-double.h>
#include <iostream>
#include <string>

int main() {
    using namespace double_conversion;
    char buf[64];
    StringBuilder sb(buf, sizeof(buf));
    DoubleToStringConverter d2s(DoubleToStringConverter::NO_FLAGS, "inf", "nan", 'e', -6, 21, 6, 0);
    assert(d2s.ToShortest(3.141592653589793, &sb));
    std::string s = sb.Finalize();

    StringToDoubleConverter s2d(StringToDoubleConverter::NO_FLAGS, 0.0, 0.0, "inf", "nan");
    int processed = 0;
    double val = s2d.StringToDouble(s.c_str(), static_cast<int>(s.size()), &processed);
    assert(std::fabs(val - 3.141592653589793) < 1e-15);
    std::cout << "double-conversion roundtrip: " << s << " -> " << val << "\n";
    return 0;
}
