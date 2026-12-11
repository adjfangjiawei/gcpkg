#include <armadillo>
#include <cmath>
#include <iostream>

int main() {
    arma::mat A = {{1.0, 2.0}, {3.0, 4.0}};
    arma::vec b = {5.0, 11.0};
    arma::vec x = arma::solve(A, b);
    std::cout << "armadillo " << arma::arma_version::as_string()
              << " x=(" << x(0) << "," << x(1) << ")\n";
    return (std::fabs(x(0) - 1.0) < 1e-6 && std::fabs(x(1) - 2.0) < 1e-6) ? 0 : 1;
}
