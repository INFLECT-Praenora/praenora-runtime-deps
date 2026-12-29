// The library praenora_deps_zarr_consumer_library of the test bundle.consumer: zarr v3 arrays on
// the local file system through the bundle's TensorStore. It is a shared library that exports one C
// function, as the Praenora runtime's service providers are. check_zarr(<directory>)
// 1. writes and reads an array with each codec of the zarr3 driver and each compressor of blosc,
//    reopening it in between,
// 2. checks the metadata that zarr v3 prescribes,
// 3. writes and reads parts of an array, and reads it converted to another data type,
// 4. checks that writes in an isolated transaction reach the file system with the commit only, and
//    not at all when the transaction is aborted or dropped,
// 5. checks that an array bound to a transaction refuses writes once the transaction has ended, and
//    cannot leave the transaction before,
// 6. checks that a missing array, a driver outside the bundle, a write to an array opened for
//    reading and an atomic transaction that writes to an array are refused with an error status,
//    and
// 7. computes with Eigen on an array read from a store, and on its transpose, without a copy
//    (matrix.cpp).
// It prints one line per check and returns the number of failed checks.
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <exception>
#include <filesystem>
#include <fstream>
#include <string>
#include <utility>
#include <vector>

#include <absl/status/status.h>
#include <nlohmann/json.hpp>
#include <tensorstore/array.h>
#include <tensorstore/auto.h>
#include <tensorstore/cast.h>
#include <tensorstore/context.h>
#include <tensorstore/index_space/dim_expression.h>
#include <tensorstore/kvstore/spec.h>
#include <tensorstore/open.h>
#include <tensorstore/open_mode.h>
#include <tensorstore/tensorstore.h>
#include <tensorstore/transaction.h>
#include <tensorstore/util/result.h>
#include <tensorstore/util/status.h>

#include "matrix.h"

#if defined(_WIN32)
#define PRAENORA_DEPS_EXPORT __declspec(dllexport)
#else
#define PRAENORA_DEPS_EXPORT __attribute__((visibility("default")))
#endif

namespace {

namespace fs = std::filesystem;
namespace ts = tensorstore;
using json = nlohmann::json;
using Store = ts::TensorStore<double, 2, ts::ReadWriteMode::read_write>;

constexpr ts::Index kSize = 8;

int failures = 0;

void check(bool ok, const std::string& what) {
    std::printf("%s: %s\n", ok ? "ok" : "FAILED", what.c_str());
    if (!ok) {
        ++failures;
    }
}

bool check_status(const absl::Status& status, const std::string& what) {
    check(status.ok(), status.ok() ? what : what + ": " + status.ToString());
    return status.ok();
}

json file_spec(const fs::path& path) {
    return {{"driver", "file"}, {"path", path.generic_string() + "/"}};
}

json spec(const fs::path& path) {
    return {{"driver", "zarr3"}, {"kvstore", file_spec(path)}};
}

// An 8x8 array of float64 in chunks of 4x4, with the given codecs.
json create_spec(const fs::path& path, const json& codecs) {
    json result = spec(path);
    result["metadata"] = {
        {"shape", {kSize, kSize}},
        {"data_type", "float64"},
        {"chunk_grid", {{"name", "regular"}, {"configuration", {{"chunk_shape", {4, 4}}}}}},
        {"codecs", codecs}};
    return result;
}

// Each call uses a new context, which shares no cache with the others.
ts::Result<Store> open(const json& spec, ts::OpenMode mode) {
    return ts::Open<double, 2, ts::ReadWriteMode::read_write>(spec, ts::Context::Default(), mode)
        .result();
}

ts::SharedArray<double, 2> values(double offset) {
    auto array = ts::AllocateArray<double>({kSize, kSize});
    for (ts::Index i = 0; i < kSize; ++i) {
        for (ts::Index j = 0; j < kSize; ++j) {
            array(i, j) = offset + static_cast<double>(i * kSize + j) / 4;
        }
    }
    return array;
}

// Whether the array at path, opened anew, holds the expected values.
bool holds(const fs::path& path, const ts::SharedArray<double, 2>& expected) {
    auto store = open(spec(path), ts::OpenMode::open);
    if (!store.ok()) {
        return false;
    }
    auto read = ts::Read<ts::zero_origin>(*store).result();
    return read.ok() && *read == expected;
}

void check_codecs(const fs::path& directory) {
    const json bytes = {{"name", "bytes"}, {"configuration", {{"endian", "little"}}}};
    const auto blosc = [](const char* compressor) -> json {
        return {{"name", "blosc"},
                {"configuration",
                 {{"cname", compressor},
                  {"clevel", 5},
                  {"shuffle", "shuffle"},
                  {"typesize", 8},
                  {"blocksize", 0}}}};
    };
    const json crc32c = {{"name", "crc32c"}};
    std::vector<std::pair<std::string, json>> chains = {
        {"bytes", json::array({bytes})},
        {"crc32c", json::array({bytes, crc32c})},
        {"gzip", json::array({bytes, {{"name", "gzip"}, {"configuration", {{"level", 5}}}}})},
        {"zstd", json::array({bytes, {{"name", "zstd"}, {"configuration", {{"level", 3}}}}})},
        {"transpose",
         json::array({{{"name", "transpose"}, {"configuration", {{"order", {1, 0}}}}}, bytes})},
        {"sharding_indexed",
         json::array({{{"name", "sharding_indexed"},
                       {"configuration",
                        {{"chunk_shape", {2, 2}},
                         {"codecs", json::array({bytes, blosc("lz4")})},
                         {"index_codecs", json::array({bytes, crc32c})}}}}})}};
    for (const char* compressor : {"blosclz", "lz4", "lz4hc", "snappy", "zlib", "zstd"}) {
        chains.emplace_back(std::string("blosc_") + compressor,
                            json::array({bytes, blosc(compressor)}));
    }
    const auto expected = values(1);
    for (const auto& [name, codecs] : chains) {
        const fs::path path = directory / name;
        auto store = open(create_spec(path, codecs), ts::OpenMode::create);
        if (!check_status(store.status(), name + ": an array is created") ||
            !check_status(ts::Write(expected, *store).status(), name + ": it is written")) {
            continue;
        }
        check(holds(path, expected), name + ": reopened, it holds the values written");
    }

    json metadata;
    std::ifstream(directory / "bytes" / "zarr.json") >> metadata;
    check(metadata.value("zarr_format", 0) == 3 && metadata.value("node_type", "") == "array",
          "zarr.json describes a zarr v3 array");
}

void check_parts(const fs::path& path) {
    auto store = open(spec(path), ts::OpenMode::open);
    if (!check_status(store.status(), "parts: an array is opened")) {
        return;
    }
    auto expected = values(1);
    auto rows = ts::AllocateArray<double>({3, kSize});
    for (ts::Index i = 0; i < 3; ++i) {
        for (ts::Index j = 0; j < kSize; ++j) {
            rows(i, j) = expected(i + 2, j) = -static_cast<double>(i * kSize + j);
        }
    }
    check_status(ts::Write(rows, *store | ts::Dims(0).SizedInterval(2, 3)).status(),
                 "parts: rows 2 to 4 are written");
    check(holds(path, expected), "parts: the other rows are unchanged");

    auto column = ts::Read<ts::zero_origin>(*store | ts::Dims(1).IndexSlice(5)).result();
    bool equal = column.ok() && column->rank() == 1 && column->shape()[0] == kSize;
    for (ts::Index i = 0; equal && i < kSize; ++i) {
        equal = (*column)(i) == expected(i, 5);
    }
    check(equal, "parts: one column is read");

    auto converted = ts::Cast<float>(*store);
    if (check_status(converted.status(), "parts: the array is converted to float32")) {
        auto read = ts::Read<ts::zero_origin>(*converted).result();
        check(read.ok() && (*read)(3, 1) == static_cast<float>(expected(3, 1)),
              "parts: the converted values are read");
    }

    auto files = ts::kvstore::Spec::FromJson(file_spec(path));
    if (check_status(files.status(), "parts: the directory is named without a format")) {
        auto read = ts::Read<ts::zero_origin>(
                        ts::Open<double, 2>(ts::AutoSpec(*files), ts::ReadWriteMode::read).result())
                        .result();
        check(read.ok() && *read == expected, "parts: the format is detected");
    }
}

// store, bound to a transaction that has ended, refuses writes.
void check_ended(const Store& store, const std::string& what) {
    check(absl::IsInvalidArgument(ts::Write(values(9), store).status()),
          "transaction: a write after " + what + " is refused");
}

void check_transactions(const fs::path& path) {
    const json bytes = {{"name", "bytes"}, {"configuration", {{"endian", "little"}}}};
    auto store = open(create_spec(path, json::array({bytes})), ts::OpenMode::create);
    if (!check_status(store.status(), "transaction: an array is created")) {
        return;
    }
    const fs::path chunk = path / "c" / "0" / "0";
    {
        ts::Transaction transaction(ts::isolated);
        auto bound = *store | transaction;
        if (!check_status(bound.status(), "transaction: an array is bound to it")) {
            return;
        }
        check_status(ts::Write(values(1), *bound).status(), "transaction: an array is written");
        check(!fs::exists(chunk), "transaction: nothing is on disk before the commit");
        check(!(*bound | ts::no_transaction).ok(),
              "transaction: an array does not leave it before it ends");
        transaction.Abort();
        // The abort ends when the last operation in the transaction does; the future is then ready.
        check(absl::IsCancelled(transaction.future().status()), "transaction: it is aborted");
        check_ended(*bound, "the abort");
        check(!fs::exists(chunk), "transaction: nothing is on disk after an abort");
    }
    {
        ts::Transaction transaction(ts::isolated);
        check_status(ts::Write(values(2), *store | transaction).status(),
                     "transaction: an array is written again");
    }
    check(!fs::exists(chunk), "transaction: nothing is on disk after it is dropped");
    {
        ts::Transaction transaction(ts::isolated);
        auto bound = *store | transaction;
        if (!check_status(bound.status(), "transaction: an array is bound to a third one")) {
            return;
        }
        check_status(ts::Write(values(3), *bound).status(),
                     "transaction: an array is written a third time");
        check(!fs::exists(chunk), "transaction: nothing is on disk before the commit");
        check_status(transaction.CommitAsync().status(), "transaction: it is committed");
        check_ended(*bound, "the commit");
    }
    check(fs::exists(chunk) && holds(path, values(3)),
          "transaction: the values are on disk after the commit");

    ts::Transaction atomic(ts::atomic_isolated);
    absl::Status status = ts::Write(values(4), *store | atomic).status();
    if (status.ok()) {
        status = atomic.CommitAsync().status();
    }
    check(!status.ok(), "transaction: an atomic one that writes to the array is refused");
    check(holds(path, values(3)), "transaction: the refused one changes nothing");
}

void check_refusals(const fs::path& directory) {
    auto missing = open(spec(directory / "missing"), ts::OpenMode::open);
    check(absl::IsNotFound(missing.status()), "opening an array that does not exist: NOT_FOUND");

    json zarr2 = spec(directory / "zarr2");
    zarr2["driver"] = "zarr";
    auto outside = open(zarr2, ts::OpenMode::open);
    check(absl::IsInvalidArgument(outside.status()),
          "opening with the driver zarr, which the bundle does not hold: INVALID_ARGUMENT");

    auto read_only =
        ts::Open(spec(directory / "bytes"), ts::OpenMode::open, ts::ReadWriteMode::read).result();
    if (check_status(read_only.status(), "an array is opened for reading")) {
        check(absl::IsInvalidArgument(ts::Write(values(9), *read_only).status()) &&
                  holds(directory / "bytes", values(1)),
              "writing to it: INVALID_ARGUMENT");
    }
}

// Whether the last of the eigenvalues is `largest` and the others are 0.
bool has_one_variance(const std::vector<double>& variances, double largest) {
    if (variances.size() != static_cast<std::size_t>(kSize)) {
        return false;
    }
    for (std::size_t i = 0; i + 1 < variances.size(); ++i) {
        if (std::fabs(variances[i]) > 1e-9) {
            return false;
        }
    }
    return std::fabs(variances.back() - largest) <= 1e-9;
}

// The values are 1 + (8 i + j) / 4. The 8 columns differ by constants, so that every element of
// their covariance matrix is the variance of 2 i, 24, and its eigenvalues are 0 and 8 * 24. For the
// rows it is the variance of j / 4, 0.375.
void check_matrix(const fs::path& path) {
    auto store = open(spec(path), ts::OpenMode::open);
    if (!check_status(store.status(), "matrix: an array is opened")) {
        return;
    }
    auto read = ts::Read<ts::zero_origin>(*store).result();
    if (!check_status(read.status(), "matrix: it is read")) {
        return;
    }
    constexpr auto element = static_cast<ts::Index>(sizeof(double));
    const ts::Index row_stride = read->byte_strides()[0] / element;
    const ts::Index column_stride = read->byte_strides()[1] / element;
    check(has_one_variance(
              principal_variances(read->data(), kSize, kSize, row_stride, column_stride), 192),
          "matrix: Eigen computes with the array in place");
    check(has_one_variance(
              principal_variances(read->data(), kSize, kSize, column_stride, row_stride), 3),
          "matrix: Eigen computes with its transpose in place");
}

}  // namespace

extern "C" PRAENORA_DEPS_EXPORT int check_zarr(const char* directory) {
    try {
        const fs::path root(directory);
        check_codecs(root);
        check_parts(root / "blosc_lz4");
        check_transactions(root / "transaction");
        check_refusals(root);
        check_matrix(root / "bytes");
    } catch (const std::exception& error) {
        check(false, std::string("exception: ") + error.what());
    }
    return failures;
}
