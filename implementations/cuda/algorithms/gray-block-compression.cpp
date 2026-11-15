#include "gray-block-compression.hpp"

#include "../utils/matrix.hpp"
#include "../executors/executors.hpp"
#include "../fractal/block/block.hpp"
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
#include <mutex>
#include <sstream>
#include <vector>

using namespace std;

namespace {
string fmt_f(float v, int prec) {
  ostringstream oss;
  oss.imbue(locale::classic());
  oss << fixed << setprecision(prec) << v;
  return oss.str();
}
} // namespace

GrayBlockCompression::GrayBlockCompression(int rbd, int dbd, int parallelism,
                                           ReductionStrategy *rs)
    : RBD(rbd), DBD(dbd), parallelism(parallelism), reduction_strategy(rs) {}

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

  // Load pixels into GPU memory
  cudaMalloc(&d_pixels, this->image_height * this->image_width);

  std::vector<uint8_t> image_pixels_linear = toLinear(this->image_pixels);

  cudaMemcpy(d_pixels, image_pixels_linear.data(), image_pixels_linear.size(), cudaMemcpyHostToDevice);

  // Assign space for fractal mappings
  size_t total_mappings = image_pixels_linear.size() / pow(RBD,2);
  cudaMalloc(&d_mappings, total_mappings * sizeof(FractalMapping)); 


  launch_compression_kernel(d_pixels, d_mappings, total_mappings, RBD, DBD, image_height, image_width);
  

  const auto t0 = chrono::high_resolution_clock::now();
  for (int i = 0; i < rows; ++i) {
    for (int j = 0; j < cols; ++j) {
      Block b = this->domain_blocks.get(i, j);
      Matrix<GrayPixel> *reduced_pixels =
          b.reduce(this->RBD, this->reduction_strategy);
      Block reduced_block(reduced_pixels, b.x, b.y, this->RBD, this->RBD);
      this->reduced_domain_blocks.set(i, j, reduced_block);
    }
  }
  const auto t1 = chrono::high_resolution_clock::now();
  const auto duration =
      chrono::duration_cast<chrono::milliseconds>(t1 - t0).count();
  cout << "build_reduced_domains: " << duration << "ms\n";

  if (run_logging::is_debug() && rows > 0 && cols > 0) {
    Block sample = this->reduced_domain_blocks.get(0, 0);
    run_logging::debug("build_reduced_domains: grid " + to_string(rows) + "x" +
                       to_string(cols) +
                       " reduced blocks; sample [0,0] domain origin (" +
                       to_string(sample.x) + "," + to_string(sample.y) +
                       ") mean=" + fmt_f(sample.mean(), 4));
  }
}

