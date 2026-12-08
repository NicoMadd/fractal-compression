#include "algorithms/gray-block-compression.hpp"
#include "fractal/block/reduction/reduction-strategy.hpp"
#include "image/metadata.hpp"
#include "pipeline/pipeline-params.hpp"
#include "pipeline/pipeline.hpp"
#include "utils/paths.hpp"
#include "utils/run_logging.hpp"
#include <exception>
#include <iostream>
#include <optional>
#include <stdexcept>
#include <string>

using namespace std;

int main(int argc, const char *argv[]) {

  try {
    std::optional<PipelineParams> parsed = PipelineParams::parse(argc, argv);
    if (!parsed.has_value()) {
      return 1;
    }
    PipelineParams params = *parsed;
    run_logging::set_debug(params.debug);

    cout << "Image path: " << params.imagePath << '\n';

    PGMAImageMetadata metadata = loadImage(params.imagePath);
    cout << "Loaded PGM: " << metadata.width << "x" << metadata.height << '\n';

    // Check that the image dimensions are multiples of the range size
    if (metadata.width % params.rangeSize != 0 || metadata.height % params.rangeSize != 0) {
      throw std::runtime_error("Image width and height must be multiples of the range size");
    }

    string runDir = file_paths::cudaProcessRunDir(params.imagePath);
    file_paths::ensureDirectoryExists(runDir);
    cout << "Process output directory: " << runDir << '\n';

    GrayBlockCompression gbc(params.rangeSize, params.domainSize,
                             new MeanReductionStrategy(), params.cuda_user_suggestion_memory_usage);

    PGMAPipeline pipeline(metadata, gbc, runDir, params.iterations,
                          params.cleanCodebook, params.imagePath);
    pipeline.run();
  } catch (const exception &e) {
    run_logging::error(e.what());
    return 1;
  }

  return 0;
}
