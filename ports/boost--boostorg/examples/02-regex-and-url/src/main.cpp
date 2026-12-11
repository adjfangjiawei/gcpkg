#include <boost/regex.hpp>
#include <boost/url.hpp>
#include <cassert>
#include <iostream>

int main() {
    auto r = boost::urls::parse_uri("https://example.org:8443/pkg/zlib?ver=1.3.1");
    assert(r.has_value() && r->host() == "example.org");
    boost::regex re("([a-z]+)=([0-9.]+)");
    boost::smatch m;
    std::string q(r->query());
    assert(boost::regex_search(q, m, re) && m[2] == "1.3.1");
    std::cout << "Boost URL+Regex host=" << r->host() << " ver=" << m[2] << "\n";
    return 0;
}
