#include <boost/describe.hpp>
#include <boost/mp11.hpp>
#include <iostream>

struct Point { int x; int y; };
BOOST_DESCRIBE_STRUCT(Point, (), (x, y))

int main() {
    Point p{3, 7};
    int sum = 0;
    boost::mp11::mp_for_each<boost::describe::describe_members<Point, boost::describe::mod_public>>([&](auto D) {
        sum += p.*D.pointer;
    });
    std::cout << "boost-describe sum=" << sum << "\n";
    return (sum == 10) ? 0 : 1;
}
