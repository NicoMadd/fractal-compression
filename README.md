# Fractal Compression Benchmarking

## Author

Im Nicolás Madeo, Software Engineer from UTN ( Universidad Tecnológica Nacional). Im currently pursuing a masters degree in Software Engineering at UNLP ( Universidad Nacional de La Plata). 

I'll be using this repository as proof for my thesis: _Comparative analysis on fractal compression algorithms with GPGPU acceleration and artificial intelligence integrations._

## Introduction

This repository holds information about analysis, code and performance benchmarks about compression algorithms. These algorithms may vary from general purpose and applications to many others, focusing primarily on fractal compression algorithms. 

The repository includes implementations in Java, C++, and CUDA.

## Layout

| Path | Purpose |
|------|--------|
| `algorithms/` | High-level algorithm description |
| `benchmarks/` | Cross-language **`RUN_RECORD.md`** + append-only **`registry.jsonl`** |
| `data/images/pgma/` | Sample ASCII PGM inputs (e.g. `lena.ascii.pgm`, `baboon.ascii.pgm`) |
| `implementations/java/compression/` | Java reference implementation |
| `implementations/cpp/` | C++ implementation for CPU |
| `implementations/cuda/` | CUDA implementation for NVIDIA GPUs |

## Running the implementations

Run the commands below from the repository root with Bash. All three examples compress the ASCII PGM (`P2`) image `data/images/pgma/lena.ascii.pgm` and reconstruct it using the resulting codebook.

### Java

Use JDK 25 or later with `javac` and `java` on `PATH`.

```bash
bash implementations/java/compression/run.sh lena -i 3 -r 16 -d 32
```

The script compiles the sources and looks for exactly one filename starting with `lena` in `data/images/pgma/`. To select a different subfolder of `data/images/`, pass its name before the image prefix. Use `-i` to set the iteration count. Java defaults to 25 iterations, range size 4, and domain size 8. Arguments after `--` are forwarded to `Main`.

Java uses binary codebooks (`.bfc`) by default. Add `--tc` to save or load text codebooks (`.fc`), or `--bc` to select binary explicitly. Use `--skip-compression` to reconstruct from an existing codebook in the selected format.

### C++

Use a C11 and C++17 toolchain that provides `gcc` and `g++` on `PATH`.

```bash
bash implementations/cpp/run.sh --release "$PWD/data/images/pgma/lena.ascii.pgm" 3 -r 16 -d 32
```

The script builds `implementations/cpp/main` and runs it with the image path and iteration count. Use an absolute image path from the repository root because the script changes to its own directory.

### CUDA

Use a Linux machine with a CUDA-capable NVIDIA GPU, a compatible NVIDIA driver, and the CUDA Toolkit. Make sure `nvcc`, `gcc`, and `g++` are on `PATH` and that your Toolkit supports the host compiler version. See the [NVIDIA CUDA installation guide for Linux](https://docs.nvidia.com/cuda/cuda-installation-guide-linux/).

If your Toolkit is installed in `/usr/local/cuda` and its compiler, headers, or libraries are outside the default search paths, set the paths in your shell before building.

```bash
export PATH="/usr/local/cuda/bin:$PATH"
export CPLUS_INCLUDE_PATH="/usr/local/cuda/include${CPLUS_INCLUDE_PATH:+:$CPLUS_INCLUDE_PATH}"
export LIBRARY_PATH="/usr/local/cuda/lib64${LIBRARY_PATH:+:$LIBRARY_PATH}"
export LD_LIBRARY_PATH="/usr/local/cuda/lib64${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
```

```bash
nvidia-smi
nvcc --version
bash implementations/cuda/run.sh --release "$PWD/data/images/pgma/lena.ascii.pgm" 3 -r 16 -d 32
```

The script builds `implementations/cuda/main` and takes the image path followed by the iteration count. It detects a target architecture with `nvidia-smi`. To select it explicitly, add `--cuda-arch` followed by the target for your GPU, such as `sm_86`. Use `--cuda-memory <MiB>` to set the GPU comparison buffer budget, or run `bash implementations/cuda/run.sh --help` to see the available options.

### Common options

- `-r` and `-d` set the range and domain block sizes in pixels. Use image dimensions that are multiples of the range size and a domain size that is a multiple of the range size and fits within the image. C++ and CUDA default to range size 4 and a domain size twice the range size.
- Java and C++ accept `-p` for compression threads and `-P` for decompression threads.
- `-c` forces compression to rebuild the codebook. The pipeline can reuse a codebook with the same image stem and block sizes by default.
- For C++ and CUDA, `--release` enables compiler optimizations. Use `--release --fc` to force an optimized rebuild.

### Outputs

The examples write to `processes/java/lena.ascii/`, `processes/cpp/lena.ascii/`, or `processes/cuda/lena.ascii/`. The codebook is saved as `codebooks/codebook_r16_d32.bfc` in the Java example and `codebooks/codebook_r16_d32.fc` in C++ and CUDA. Each run directory contains `original.pgm` and reconstructed frames such as `iterations/iter_3.pgm` alongside `iterations/benchmark.csv`. Rerunning decompression for the same image replaces the contents of its `iterations/` directory.

C++ and CUDA also save `final.pgm`. Java writes `run_manifest.json` and appends a run record to `benchmarks/registry.jsonl`.
