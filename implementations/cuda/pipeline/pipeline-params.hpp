#pragma once

#include <cstddef>
#include <string>
#include <optional>


class PipelineParams {
  public:
    std::string imagePath;
    int iterations = 0;
    int rangeSize = 4;
    int domainSize = 8;
    /** When true, always re-run compression and overwrite the on-disk codebook (Java `-c`). */
    bool cleanCodebook = false;
    bool debug = false;
    // Comparison buffer budget in bytes. Zero uses available CUDA memory.
    std::size_t cuda_user_suggestion_memory_usage = 0;

    /** Parse CUDA pipeline arguments. argv[0] is the program name. */
    static std::optional<PipelineParams> parse(int argc, const char* argv[]);

    static void printUsage(const char* programPath);
};
