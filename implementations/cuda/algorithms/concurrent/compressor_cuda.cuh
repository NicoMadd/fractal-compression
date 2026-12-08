#pragma once

#include <cstddef>
#include <cstdint>
#include "../../fractal/mapping/fractal-mapping.hpp"


void launch_compression_kernel(
    const uint8_t* d_pixels, 
    FractalMapping* d_mappings, 
    int total_mappings, 
    int rbd, 
    int dbd, 
    int image_height, 
    int image_width,
    std::size_t cuda_user_suggestion_memory_usage);
