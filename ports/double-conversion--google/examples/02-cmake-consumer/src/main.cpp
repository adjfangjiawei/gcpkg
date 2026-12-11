#include <double-conversion/string-to-double.h>
#include <iostream>
int main() {
    double_conversion::StringToDoubleConverter c(0, 0.0, 0.0, "inf", "nan");
    int n = 0;
    std::cout << "CMake double-conversion=" << c.StringToDouble("42.5", 4, &n) << "\n";
    return 0;
}
