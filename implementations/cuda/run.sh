#!/usr/bin/env bash
# No `set -u` so an empty `pass_args` is safe in all bash versions
set -eo pipefail

cd "$(dirname "$0")"

# Set FORCE_COMPILE=1 or pass --fc to rebuild even if the build is current.
FORCE_COMPILE="${FORCE_COMPILE:-0}"

print_usage() {
  cat <<'EOF'
Usage: run.sh [build options] <image.pgm> <iterations> [range [domain]] [pipeline options]

Build options:
  --cuda-arch <arch>  Override CUDA_ARCH (e.g. sm_86). Default: detect the GPU,
                      or use sm_75 if detection fails.
  --fc                Force a rebuild (also: FORCE_COMPILE=1).
  --release           Build with optimizations.
  -h, --help          Show this help.

Pipeline options:
  -r <size>           Override the range size (default: 4).
  -d <size>           Override the domain size (default: twice the range size).
  -m, --cuda-memory <MiB>  Comparison buffer budget (default: 0, available VRAM).
  -c                  Rebuild the codebook.
  --debug             Enable verbose output.
EOF
}

# Set flags used by both Mac and Linux
COMMON_FLAGS=(-std=c++17 -Werror -Wall -Wextra -Wno-deprecated-declarations)

# Handle platform-specific quirks
if [[ "$OSTYPE" == "darwin"* ]]; then
    # Mac (Clang / libc++)
    PLATFORM_FLAGS=(-D_LIBCPP_REMOVE_TRANSITIVE_INCLUDES)
else
    # Linux (GCC / libstdc++)
    PLATFORM_FLAGS=(-D_GLIBCXX_RELEASE) # Strict include hygiene for modern GCC
fi

pass_args=()
force_compile_arg=0
release_arg=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help)
      print_usage
      exit 0
      ;;
    --fc) force_compile_arg=1 ;;
    --release) release_arg=1 ;;
    --cuda-arch)
      if [[ -z "${2:-}" || "$2" == -* ]]; then
        echo "Usage: --cuda-arch requires a CUDA architecture (e.g. sm_86)." >&2
        exit 2
      fi
      CUDA_ARCH="$2"
      shift
      ;;
    -m|--cuda-memory)
      if [[ -z "${2:-}" ]]; then
        echo "Usage: $1 requires a budget in MiB." >&2
        exit 2
      fi
      pass_args+=("$1" "$2")
      shift
      ;;
    *) pass_args+=("$1") ;;
  esac
  shift
done

# Development flags or release flags
if [[ "$release_arg" -eq 1 ]]; then
  COMMON_FLAGS+=(-O3)
  echo "Using release flags"
else
  COMMON_FLAGS+=(-O0 -g)
  echo "Using development flags"
fi

# Use an explicit override or detect the GPU and target an architecture nvcc supports.
if [[ -z "${CUDA_ARCH:-}" ]]; then
  gpu_id="${CUDA_VISIBLE_DEVICES%%,*}"
  compute_cap=$(nvidia-smi -i "${gpu_id:-0}" --query-gpu=compute_cap --format=csv,noheader 2>/dev/null) || compute_cap=
  if [[ "$compute_cap" =~ ^[[:space:]]*([0-9]+)\.([0-9]+)[[:space:]]*$ ]]; then
    gpu_sm="${BASH_REMATCH[1]}${BASH_REMATCH[2]}"
    best_sm=0
    while IFS= read -r target; do
      if [[ "$target" =~ ^sm_([0-9]+)$ ]]; then
        target_sm="${BASH_REMATCH[1]}"
        if (( target_sm <= gpu_sm && target_sm > best_sm )); then
          best_sm="$target_sm"
        fi
      fi
    done < <(nvcc --list-gpu-code)
    if (( best_sm == 0 )); then
      echo "No nvcc target found for GPU compute capability $compute_cap. Set CUDA_ARCH or use --cuda-arch." >&2
      exit 1
    fi
    CUDA_ARCH="sm_$best_sm"
  else
    CUDA_ARCH=sm_75
  fi
fi
echo "CUDA architecture: $CUDA_ARCH"

NVCC_FLAGS=(-std=c++17 -arch="${CUDA_ARCH}" -Xcompiler -Wall,-Wextra)
if [[ "$release_arg" -eq 1 ]]; then
  NVCC_FLAGS+=(-O3)
else
  NVCC_FLAGS+=(-O0 -g)
fi

# All .cpp files under this directory (recursive)
sources=()
while IFS= read -r f; do
  sources+=("$f")
done < <(find . -name '*.cpp' | LC_ALL=C sort)

cuda_sources=()
while IFS= read -r f; do
  cuda_sources+=("$f")
done < <(find . -name '*.cu' | LC_ALL=C sort)

cuda_objects=()
for f in "${cuda_sources[@]}"; do
  cuda_objects+=("${f%.cu}.o")
done

should_compile=0
case "${FORCE_COMPILE}" in
  1|true|yes|on) should_compile=1 ;;
esac
[[ "$force_compile_arg" -eq 1 ]] && should_compile=1

build_config="$CUDA_ARCH:$release_arg"
if [[ ! -f .cuda-build-config || "$(< .cuda-build-config)" != "$build_config" ]]; then
  should_compile=1
fi

# Miniz (C) for DEFLATE .zip baselines, same as Java {@code ZipOutputStream} / level 9
miniz_c=(third_party/miniz.c third_party/miniz_tdef.c third_party/miniz_tinfl.c third_party/miniz_zip.c)
miniz_o=()
for c in "${miniz_c[@]}"; do
  miniz_o+=("${c%.c}.o")
done

if [[ "$should_compile" -eq 0 && -f main ]]; then
  for f in "${sources[@]}"; do
    if [[ "$f" -nt main ]]; then
      should_compile=1
      break
    fi
  done
  for c in "${miniz_c[@]}"; do
    o="${c%.c}.o"
    if [[ ! -f "$o" || "$c" -nt "$o" || "$c" -nt main ]]; then
      should_compile=1
      break
    fi
  done
  for f in "${cuda_sources[@]}"; do
    o="${f%.cu}.o"
    if [[ ! -f "$o" || "$f" -nt "$o" || "$o" -nt main ]]; then
      should_compile=1
      break
    fi
  done
else
  should_compile=1
fi

if [[ "$should_compile" -eq 1 ]]; then
  for c in "${miniz_c[@]}"; do
    o="${c%.c}.o"
    # Third-party C; -Werror would fail on all warnings in miniz
    gcc -O3 -std=c11 -c -I"$(pwd)/third_party" -o "$o" "$c"
  done
  # stb_image_write.h uses sprintf in HDR path (not used for our PNGs); third-party
  for f in "${cuda_sources[@]}"; do
    o="${f%.cu}.o"
    nvcc "${NVCC_FLAGS[@]}" -c "$f" -o "$o"
  done

  g++ "${COMMON_FLAGS[@]}" "${PLATFORM_FLAGS[@]}" \
    -o main "${sources[@]}" "${cuda_objects[@]}" "${miniz_o[@]}" -lcudart
  printf '%s\n' "$build_config" > .cuda-build-config
  echo "Compiled executable: ./main"
else
  echo "Skipping compile (main executable up to date). Set FORCE_COMPILE=1 or use --fc to rebuild."
fi

run_debug=0
for arg in "${pass_args[@]}"; do
  if [[ "$arg" == "--debug" ]]; then
    run_debug=1
    break
  fi
done
if [[ "$run_debug" -eq 1 ]]; then
  echo "Running ./main (verbose: --debug)…"
else
  echo "Running ./main…"
fi
if [[ ${#pass_args[@]} -gt 0 ]]; then
  ./main "${pass_args[@]}"
else
  ./main
fi

echo "Execution completed."
