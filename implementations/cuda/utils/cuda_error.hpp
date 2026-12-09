#pragma once

#include <cuda_runtime.h>

#include <cstddef>
#include <iomanip>
#include <memory>
#include <sstream>
#include <stdexcept>
#include <string>

namespace cuda_utils {

inline void check(cudaError_t status, const char* operation) {
    if (status != cudaSuccess) {
        throw std::runtime_error(std::string(operation) + ": " + cudaGetErrorString(status));
    }
}

inline std::string format_allocation_size(std::size_t bytes) {
    constexpr double scale = 1024.0;
    constexpr const char* units[] = {"KiB", "MiB", "GiB", "TiB", "PiB", "EiB"};
    constexpr std::size_t unit_count = sizeof(units) / sizeof(units[0]);
    double amount = static_cast<double>(bytes) / scale;
    std::size_t unit_index = 0;

    while (amount >= scale && unit_index + 1 < unit_count) {
        amount /= scale;
        ++unit_index;
    }

    std::ostringstream formatted;
    formatted << std::fixed << std::setprecision(amount < 1.0 ? 3 : 2)
              << amount << ' ' << units[unit_index];
    return formatted.str();
}

struct DeviceFree {
    void operator()(void* pointer) const noexcept { cudaFree(pointer); }
};

template <typename T>
using DeviceBuffer = std::unique_ptr<T, DeviceFree>;

template <typename T>
DeviceBuffer<T> allocate(std::size_t bytes, const char* description) {
    T* pointer = nullptr;
    const cudaError_t status = cudaMalloc(&pointer, bytes);
    if (status != cudaSuccess) {
        const char* prefix = status == cudaErrorMemoryAllocation ? "CUDA OOM allocating " : "CUDA error allocating ";
        throw std::runtime_error(std::string(prefix) + description + " (" + format_allocation_size(bytes) + "): " +
                                 cudaGetErrorString(status));
    }
    return DeviceBuffer<T>(pointer);
}

} // namespace cuda_utils
