#include <iostream>
#include <unicode/uversion.h>
#include <unicode/unistr.h>

int main() {
    UVersionInfo ver;
    u_getVersion(ver);
    char buf[U_MAX_VERSION_STRING_LENGTH];
    u_versionToString(ver, buf);
    icu::UnicodeString s = icu::UnicodeString::fromUTF8("hello icu");
    s.toUpper();
    std::string out;
    s.toUTF8String(out);
    std::cout << "icu4c=" << buf << " upper=" << out << "\n";
    return 0;
}
