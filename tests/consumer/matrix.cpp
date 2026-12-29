// Computations with the bundle's Eigen for the programs of the test bundle.consumer (matrix.h). The
// file is compiled as C++17 into the first program and as C++20 into the library that links
// TensorStore, which passes it an array that it read from a zarr store.
#include "matrix.h"

#include <Eigen/Dense>

std::string eigen_version() {
    return EIGEN_VERSION_STRING;
}

std::vector<double> principal_variances(const double* data, std::ptrdiff_t rows,
                                        std::ptrdiff_t columns, std::ptrdiff_t row_stride,
                                        std::ptrdiff_t column_stride) {
    using Matrix = Eigen::Matrix<double, Eigen::Dynamic, Eigen::Dynamic, Eigen::RowMajor>;
    using Strides = Eigen::Stride<Eigen::Dynamic, Eigen::Dynamic>;
    const Eigen::Map<const Matrix, Eigen::Unaligned, Strides> matrix(
        data, rows, columns, Strides(row_stride, column_stride));
    const Eigen::RowVectorXd mean = matrix.colwise().mean();
    const Eigen::MatrixXd centered = matrix.rowwise() - mean;
    const Eigen::MatrixXd covariance =
        centered.transpose() * centered / static_cast<double>(rows - 1);
    const Eigen::SelfAdjointEigenSolver<Eigen::MatrixXd> solver(covariance,
                                                                Eigen::EigenvaluesOnly);
    if (solver.info() != Eigen::Success) {
        return {};
    }
    const Eigen::VectorXd& variances = solver.eigenvalues();
    return std::vector<double>(variances.begin(), variances.end());
}
