#include <cassert>
#include <iostream>
#include <string>

#include "base/files/file_path.h"
#include "client/settings.h"
#include "util/misc/uuid.h"

int main() {
    crashpad::UUID id;
    assert(id.InitializeWithNew());
    std::string s = id.ToString();
    assert(s.size() == 36);
    assert(s[8] == '-' && s[13] == '-' && s[18] == '-' && s[23] == '-');

    std::cout << "crashpad OK uuid=" << s << "\n";
    return 0;
}
