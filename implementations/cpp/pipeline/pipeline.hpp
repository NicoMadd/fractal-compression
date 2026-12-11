#pragma once

#include "../algorithms/gray-block-compression.hpp"
#include "../fractal/mapping/fractal-mapping.hpp"
#include "../image/metadata.hpp"
#include "../pipeline/pipeline-params.hpp"
#include <string>
#include <vector>

using namespace std;

struct DecompressResult {
  double mse = 0;
  double mae = 0;
  double psnr = 0;
};

class PGMAPipeline {
  public:
    PGMAPipeline(PGMAImageMetadata& metadata, GrayBlockCompression& gbc, PipelineParams& params);
    void run();
  private:
    PGMAImageMetadata metadata;
    GrayBlockCompression gbc;
    PipelineParams params;

    vector<FractalMapping>* compress();
    DecompressResult decompress(vector<FractalMapping>* fractalMappings);
};
