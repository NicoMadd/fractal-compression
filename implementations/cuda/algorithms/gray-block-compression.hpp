#pragma once

#include <cstddef>
#include <cstdint>
#include <vector>
#include <cuda_runtime.h>
#include <cuda_runtime_api.h>
#include "../fractal/mapping/fractal-mapping.hpp"
#include "../image/metadata.hpp"
#include "../fractal/block/block.hpp"
#include "../fractal/block/reduction/reduction-strategy.hpp"
#include "../utils/matrix.hpp"
#include "./concurrent/compressor_cuda.cuh"

using namespace std;

class GrayBlockCompression {
  public:
    GrayBlockCompression(int rbd, int dbd, ReductionStrategy* rs, size_t cuda_user_suggestion_memory_usage = 0);
    vector<FractalMapping>* compress(PGMAImageMetadata metadata);
    int range_size();
    int domain_size();
    ReductionStrategy* get_reduction_strategy();

  private:
    // RANGE BLOCK DIMENSION
    int RBD;

    // DOMAIN BLOCK DIMENSION
    int DBD;

    size_t cuda_user_suggestion_memory_usage;

    int image_width;
    int image_height;
    Matrix<GrayPixel>* image_pixels = nullptr;

    Matrix<Block> domain_blocks;
    Matrix<Block> range_blocks;
    Matrix<Block> reduced_domain_blocks;

    ReductionStrategy* reduction_strategy;
    FractalMapping* h_mappings = nullptr;

    // GPU vars
    uint8_t* d_pixels = nullptr;


    vector<uint8_t> map_pixels_to_linear();
    void finalize_range_match(const FractalMapping& mapping,
                              vector<FractalMapping>* fractal_mappings, int& done, int total_ranges, int step);
    vector<FractalMapping>* build_fractal_mappings();

};
