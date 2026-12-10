#include <Eigen/Geometry>
#include <iostream>
int main() {
    Eigen::Quaterniond q(Eigen::AngleAxisd(1.57079632679, Eigen::Vector3d::UnitZ()));
    Eigen::Vector3d v = q * Eigen::Vector3d(1, 0, 0);
    std::cout << "eigen CMake Quaternion OK: (" << v.x() << ", " << v.y() << ")\n";
    return 0;
}
