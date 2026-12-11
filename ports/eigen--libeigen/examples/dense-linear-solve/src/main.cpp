#include <Eigen/Dense>
#include <cmath>
#include <iostream>

int main() {
    Eigen::Matrix3d A;
    A << 4, 1, 2,
         1, 3, 0,
         2, 0, 5;
    Eigen::Vector3d b(7, 4, 7);
    Eigen::Vector3d x = A.ldlt().solve(b);
    double err = (A * x - b).norm();
    if (err > 1e-12) return 1;
    std::cout << "eigen dense LDLT solve OK: err=" << err << " x=" << x.transpose() << "\n";
    return 0;
}
