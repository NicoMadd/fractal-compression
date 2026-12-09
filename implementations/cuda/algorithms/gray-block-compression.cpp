#include "gray-block-compression.hpp"

#include "../utils/matrix.hpp"
#include "../executors/executors.hpp"
#include "../fractal/block/block.hpp"
#include "../utils/cuda_error.hpp"
#include "../utils/run_logging.hpp"
#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <cuda_runtime.h>
#include <cuda_runtime_api.h>
#include <driver_types.h>
#include <iomanip>
#include <iostream>
#include <memory>
#include <mutex>
#include <sstream>
#include <vector>

using namespace std;

GrayBlockCompression::GrayBlockCompression(int rbd, int dbd, ReductionStrategy *rs, size_t cuda_user_suggestion_memory_usage)
    : RBD(rbd), DBD(dbd), cuda_user_suggestion_memory_usage(cuda_user_suggestion_memory_usage), reduction_strategy(rs) {}

int GrayBlockCompression::range_size() { return this->RBD; }

int GrayBlockCompression::domain_size() { return this->DBD; }

ReductionStrategy *GrayBlockCompression::get_reduction_strategy() {
  return this->reduction_strategy;
}

vector<FractalMapping> *
GrayBlockCompression::compress(PGMAImageMetadata metadata) {

  this->image_height = metadata.height;
  this->image_width = metadata.width;
  this->image_pixels = metadata.pixels;

  int range_rows = this->image_height / this->RBD;
  int range_cols = this->image_width / this->RBD;
  int domain_rows = this->image_height / this->DBD;
  int domain_cols = this->image_width / this->DBD;

  run_logging::debug(
      "Compress: image " + to_string(this->image_width) + "x" +
      to_string(this->image_height) + ", range " + to_string(this->RBD) +
      ", domain " + to_string(this->DBD) + " -> " + to_string(range_cols) +
      "x" + to_string(range_rows) + " ranges, " + to_string(domain_cols) + "x" +
      to_string(domain_rows) + " domains");


  

  run_logging::debug(
      "Compress: searching best domain + transform per range block...");
  vector<FractalMapping> *fractal_mappings = this->build_fractal_mappings();

  run_logging::debug("Compression Finished!");
  return fractal_mappings;
}



vector<FractalMapping>* GrayBlockCompression::build_fractal_mappings() {
  std::vector<uint8_t> image_pixels_linear = toLinear(this->image_pixels);
  auto d_pixels = cuda_utils::allocate<uint8_t>(image_pixels_linear.size(), "compression input image");
  cuda_utils::check(cudaMemcpy(d_pixels.get(), image_pixels_linear.data(), image_pixels_linear.size(), cudaMemcpyHostToDevice),
                    "Copying compression input image to CUDA");

  // Assign space for fractal mappings
  size_t total_mappings = (image_height / RBD) * (image_width / RBD);
  auto h_mappings = std::make_unique<std::vector<FractalMapping>>(total_mappings);
  launch_compression_kernel(d_pixels.get(), h_mappings->data(), total_mappings, RBD, DBD, image_height, image_width,
                            cuda_user_suggestion_memory_usage);

  return h_mappings.release();
}

