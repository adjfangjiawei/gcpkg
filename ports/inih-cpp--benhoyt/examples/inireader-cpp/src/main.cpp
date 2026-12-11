#include <INIReader.h>
#include <iostream>

int main() {
    std::string cfg = "[app]\nname = gcpkg\nthreads = 8\nenabled = true\n";
    INIReader reader(cfg.data(), cfg.size());
    if (reader.ParseError() != 0) return 1;
    if (reader.Get("app", "name", "") != "gcpkg" || reader.GetInteger("app", "threads", 0) != 8) return 2;
    std::cout << "inih-cpp INIReader OK: name=" << reader.Get("app", "name", "")
              << " enabled=" << reader.GetBoolean("app", "enabled", false) << "\n";
    return 0;
}
