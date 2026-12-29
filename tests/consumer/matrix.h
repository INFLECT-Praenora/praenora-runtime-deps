// Computations with the bundle's Eigen for the programs of the test bundle.consumer (matrix.cpp).
// The callers pass a pointer and strides and do not include Eigen's headers.
#ifndef PRAENORA_DEPS_MATRIX_H
#define PRAENORA_DEPS_MATRIX_H

#include <cstddef>
#include <string>
#include <vector>

// The version that Eigen's headers state.
std::string eigen_version();

// The eigenvalues, in increasing order, of the covariance matrix of the columns of a matrix. Eigen
// reads the matrix where it is, without a copy: the element (i, j) is
// data[i * row_stride + j * column_stride].
std::vector<double> principal_variances(const double* data, std::ptrdiff_t rows,
                                        std::ptrdiff_t columns, std::ptrdiff_t row_stride,
                                        std::ptrdiff_t column_stride);

#endif
