#include <Eigen/Sparse>
#include <iostream>
#include <vector>

int main() {
    int n = 10;
    std::vector<Eigen::Triplet<double>> trips;
    for (int i = 0; i < n; ++i) {
        trips.emplace_back(i, i, 2.0);
        if (i > 0) trips.emplace_back(i, i - 1, -1.0);
        if (i + 1 < n) trips.emplace_back(i, i + 1, -1.0);
    }
    Eigen::SparseMatrix<double> A(n, n);
    A.setFromTriplets(trips.begin(), trips.end());
    Eigen::VectorXd b = Eigen::VectorXd::Ones(n);
    Eigen::ConjugateGradient<Eigen::SparseMatrix<double>> cg;
    cg.compute(A);
    Eigen::VectorXd x = cg.solve(b);
    if ((A * x - b).norm() > 1e-8) return 1;
    std::cout << "eigen sparse CG OK: iters=" << cg.iterations() << "\n";
    return 0;
}
