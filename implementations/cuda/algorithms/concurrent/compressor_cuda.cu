


#include "compressor_cuda.cuh"
#include <cstdint>
#include <cfloat>
#include <iomanip>
#include <sstream>
#include <iostream>
#include <limits>
#include <stdexcept>
#include <string>

constexpr int comparisonBlockSize = 1024;

static std::string format_allocation_size(size_t bytes) {
    constexpr double scale = 1024.0;
    constexpr const char* units[] = {"KiB", "MiB", "GiB", "TiB", "PiB", "EiB"};
    constexpr size_t unit_count = sizeof(units) / sizeof(units[0]);
    double amount = static_cast<double>(bytes) / scale;
    size_t unit_index = 0;

    while (amount >= scale && unit_index + 1 < unit_count) {
        amount /= scale;
        ++unit_index;
    }

    std::ostringstream formatted;
    formatted << std::fixed << std::setprecision(amount < 1.0 ? 3 : 2)
              << amount << ' ' << units[unit_index];
    return formatted.str();
}

struct RangeDomainComparison {
    int range_block_index;
    int domain_block_index;
    int transformation_index;
    float error = FLT_MAX;
    float scale;
    float offset;
};

/**
 * @brief Returns the amount of memory to be used by the CUDA device in bytes.
 * 
 */

size_t get_cuda_memory(size_t user_suggestion) {

    // Get the amount of free and total memory on the CUDA device
    size_t free_mem, total_mem;
    const cudaError_t status = cudaMemGetInfo(&free_mem, &total_mem);
    if (status != cudaSuccess) {
        throw std::runtime_error(std::string("Querying available CUDA memory: ") + cudaGetErrorString(status));
    }
    if (user_suggestion == 0) {
        return free_mem;
    }

    size_t to_be_allocated_mem = min(user_suggestion, free_mem);

    if(to_be_allocated_mem < user_suggestion){
        std::cerr << "Warning: CUDA memory budget reduced from "
          << format_allocation_size(user_suggestion) << " to "
          << format_allocation_size(to_be_allocated_mem) << '\n';
    }

    return to_be_allocated_mem;
}

/**
 * @brief Reads a pixel of the transformed domain from the original buffer.
 *
 * pixels contains all reduced domains, stored consecutively in row-major order.
 * domain_start is the first pixel of the selected domain.
 * size is the reduced domain's width and height, equal to rbd.
 *
 * row and col select a position in the transformed domain. The switch finds
 * where that pixel comes from in the original domain, then reads it using:
 * domain_start + source_row * size + source_col.
 *
 * @return The gray value as a float, before applying scale and offset.
 */
__device__ float read_domain_pixel(
    const uint8_t* pixels,
    int domain_start,
    int size,
    int row,
    int col,
    TransformationType transformation
) {
    int source_row = row;
    int source_col = col;
    const int last = size - 1;

    switch (transformation) {
        case TransformationType::IDENTITY:
            break;

        case TransformationType::ROTATION_CW_90:
            source_row = last - col;
            source_col = row;
            break;

        case TransformationType::ROTATION_CW_180:
            source_row = last - row;
            source_col = last - col;
            break;

        case TransformationType::ROTATION_CCW_90:
            source_row = col;
            source_col = last - row;
            break;

        case TransformationType::REFLECTION_HZ:
            source_col = last - col;
            break;

        case TransformationType::REFLECTION_VC:
            source_row = last - row;
            break;

        case TransformationType::REFLECTION_FD:
            source_row = col;
            source_col = row;
            break;

        case TransformationType::REFLECTION_SD:
            source_row = last - col;
            source_col = last - row;
            break;
    }

    int index = domain_start + source_row * size + source_col;
    return pixels[index];
}

/** calculate s */

__device__ float calculate_scale(
    const uint8_t* pixels,
    const uint8_t* reduced_pixels,
    int rbd,
    int range_start_x,
    int range_start_y,
    int image_width,
    int domain_start,
    float range_mean,
    float domain_mean,
    TransformationType transformation
) {
    float numerator = 0.0f;
    float denominator = 0.0f;

    for (int i = 0; i < rbd; ++i) {
        for (int j = 0; j < rbd; ++j) {
            int range_pixel_index = (range_start_y + i) * image_width
                                  + range_start_x + j;
            float range_pixel = pixels[range_pixel_index];
            float domain_pixel = read_domain_pixel(
                reduced_pixels, domain_start, rbd, i, j, transformation
            );
            float range_diff = range_pixel - range_mean;
            float domain_diff = domain_pixel - domain_mean;
            numerator += range_diff * domain_diff;
            denominator += domain_diff * domain_diff;
        }
    }

    if (denominator == 0.0f) {
        return 0.0f; // Avoid division by zero
    }

    return numerator / denominator;
}

/**
 * calculate o
 */

 __device__ float calculate_offset(float range_mean, float domain_mean, float scale) {
    return range_mean - scale * domain_mean;
}

/** Build RangeDomainComparison */

__device__ RangeDomainComparison build_comparison(int range_block_index, int domain_block_index, int transformation_index, float error, float scale, float offset) {
    RangeDomainComparison comparison;
    comparison.range_block_index = range_block_index;
    comparison.domain_block_index = domain_block_index;
    comparison.transformation_index = transformation_index;
    comparison.error = error;
    comparison.scale = scale;
    comparison.offset = offset;
    return comparison;
}


/*
 * Kernel for comparing the range blocks to the reduced domain blocks.
 */

__global__ void comparison_kernel(
    const uint8_t *d_pixels,
    const uint8_t *d_reduced_pixels,
    RangeDomainComparison *d_comparisons,
    int batch_start_range,
    int batch_size,
    int rbd,
    int dbd,
    int image_height,
    int image_width
        ){

    int candidate_index = blockIdx.x * blockDim.x + threadIdx.x;

    if (candidate_index >= batch_size) {
        return; // Out of bounds, exit the kernel.
    }


    int total_domains = (image_height / dbd) * (image_width / dbd);

    int range_index = batch_start_range + candidate_index / (total_domains * 8);
    int domain_index = (candidate_index / 8) % total_domains;
    int transformation_index = candidate_index % 8;
    auto transformation = static_cast<TransformationType>(transformation_index);


    // Each thread needs to compute the error for its assigned range-domain pair and transformation.
    // Obtain de range pixels for the current range block.
    int ranges_per_row = image_width / rbd;
    int range_row = range_index / ranges_per_row;
    int range_col = range_index % ranges_per_row;

    int range_start_x = range_col * rbd;
    int range_start_y = range_row * rbd;

    float range_mean = 0.0f;
    for (int i = 0; i < rbd; ++i) {
        for (int j = 0; j < rbd; ++j) {
            int pixel_x = range_start_x + j;
            int pixel_y = range_start_y + i;

            int pixel_index = pixel_y * image_width + pixel_x;
            range_mean += d_pixels[pixel_index];
        }
    }

    // Calculate the mean of the range block pixels. Divide by the total number of pixels in the range block (rbd * rbd).
    range_mean /= (rbd * rbd);

    // Obtain the reduced domain pixels for the current domain block.
    int domain_start = domain_index * rbd * rbd;
   
    float domain_mean = 0.0f;
    for (int i = 0; i < rbd; ++i) {
        for (int j = 0; j < rbd; ++j) {
            int pixel_index = domain_start + i * rbd + j;
            domain_mean += d_reduced_pixels[pixel_index];
        }
    }

    domain_mean /= (rbd * rbd);

    // Compute s and o using the least squares method.
    float scale = calculate_scale(
        d_pixels, d_reduced_pixels, rbd,
        range_start_x, range_start_y, image_width, domain_start,
        range_mean, domain_mean, transformation
    );
    float offset = calculate_offset(range_mean, domain_mean, scale);

    // Compute the error between the range block and the transformed domain block.
    float error = 0.0f;
    for (int i = 0; i < rbd; ++i) {
        for (int j = 0; j < rbd; ++j) {
            int range_pixel_index = (range_start_y + i) * image_width
                                  + range_start_x + j;
            float range_pixel = d_pixels[range_pixel_index];
            float domain_pixel = read_domain_pixel(
                d_reduced_pixels, domain_start, rbd, i, j, transformation
            );
            float approx_range_pixel = scale * domain_pixel + offset;
            float diff = range_pixel - approx_range_pixel;
            error += diff * diff;
        }
    }

    // Store the results in the d_comparisons array at the batch index.
    d_comparisons[candidate_index] = build_comparison(range_index, domain_index, transformation_index, error, scale, offset);

}


/*
 * Kernel for reducing the domains of the image.
 */

__global__ void domain_reduction_kernel(const uint8_t* d_pixels, uint8_t* d_reduced_pixels, int rdb, int dbd, int image_height, int image_width){

    // Locate this block's domain in the source image.
    const int domain_start_x = blockIdx.x * dbd;
    const int domain_start_y = blockIdx.y * dbd;

    // This thread's coordinates in the reduced domain.
    const int reduced_row = threadIdx.y;
    const int reduced_col = threadIdx.x;

    /*
     * blockIdx.y identifies the row; gridDim.x is the number of domains per row.
     * Their product counts the domains in all preceding rows.
     * blockIdx.x adds this block's position within the current row.
     */
    const int domain_index = blockIdx.y * gridDim.x + blockIdx.x;

    // Number of source pixels represented by one output pixel in each dimension.
    const int reduction_ratio = dbd / rdb;
    float sum = 0.0f;

    // Visit this thread's reduction_ratio x reduction_ratio source region.
    for (int row = 0; row < reduction_ratio; ++row) {
        for (int col = 0; col < reduction_ratio; ++col) {
            // Convert the thread-local position and loop offsets to image coordinates.
            const int source_row = domain_start_y + reduced_row * reduction_ratio + row;
            const int source_col = domain_start_x + reduced_col * reduction_ratio + col;
            // The image is row-major, so flatten (row, col) into one array index.
            sum += d_pixels[source_row * image_width + source_col];
        }
    }

    // Divide by the number of source pixels and convert the mean to a gray value.
    const int samples = reduction_ratio * reduction_ratio;
    const uint8_t reduced_value = static_cast<uint8_t>(sum / samples);

    // Place this value after all previous domains and at this thread's row-major position.
    const int output_index = domain_index * rdb * rdb + reduced_row * rdb + reduced_col;
    d_reduced_pixels[output_index] = reduced_value;

}

/*
    * Kernel for selecting the best candidate for each range block.
*/

__global__ void candidate_selection_kernel(
    const int total_mappings, 
    const int total_domains, 
    RangeDomainComparison* d_comparisons, 
    RangeDomainComparison* d_chosen_candidates, 
    const int distinct_ranges_in_batch,

    const int batch_size) {


    int range_index = blockIdx.x * blockDim.x + threadIdx.x;



    if (range_index >= distinct_ranges_in_batch || range_index >= total_mappings) {
        return; // Out of bounds, exit the kernel.
    }

    int domains_per_range = total_domains * 8; // 8 transformations per domain
    int start_candidate_index = range_index * domains_per_range;


    RangeDomainComparison best_candidate = d_comparisons[start_candidate_index];

    for (int i = 1; i < domains_per_range; ++i) {
        int candidate_index = start_candidate_index + i;
        if (candidate_index >= batch_size) {
            break; // Out of bounds for this batch
        }
        RangeDomainComparison current_candidate = d_comparisons[candidate_index];


        if (current_candidate.error < best_candidate.error) {
            best_candidate = current_candidate;
        }

    }

    // Store the best candidate for this range block
    d_chosen_candidates[best_candidate.range_block_index] = best_candidate;
}


/**
 * Launches the compression kernel on the GPU. This should provide as output the fractal mappings for the input image.
 * @param d_pixels Pointer to the device memory containing the input pixels.
 * @param d_mappings Pointer to the device memory containing the fractal mappings.
 * @param total_mappings Number of fractal mappings.
 * @param rbd Range block dimension.
 * @param dbd Domain block dimension.
 * @param image_height Image height.
 * @param image_width Image width.
 * @param cuda_user_suggestion_memory_usage Comparison buffer budget in bytes, or zero to use available memory.
 */
void launch_compression_kernel(
        const uint8_t *d_pixels, 
        FractalMapping *h_mappings, 
        int total_mappings,
        int rbd, 
        int dbd, 
        int image_height, 
        int image_width,
        size_t cuda_user_suggestion_memory_usage) {

    if (total_mappings == 0) {
        return;
    }

    const int domain_rows = image_height / dbd;
    const int domain_cols = image_width / dbd;
    const int64_t domain_count = static_cast<int64_t>(domain_rows) * domain_cols;
    if (domain_count <= 0) {
        throw std::runtime_error("Compression requires at least one complete domain block");
    }

    // Allocate reduced domain blocks
    // Total size is total reduced blocks which is the same as total_mappings
    // times range_block_size which is rbd square as long as we keep square sized blocks.
    uint8_t* d_reduced_pixels = nullptr;
    const size_t reduced_pixels_bytes = static_cast<size_t>(image_height) * image_width;
    const cudaError_t reduced_pixels_error = cudaMalloc(&d_reduced_pixels, reduced_pixels_bytes);
    if (reduced_pixels_error == cudaErrorMemoryAllocation) {
        throw std::runtime_error("CUDA OOM allocating reduced domains: " + format_allocation_size(reduced_pixels_bytes));
    }

    // Allocate memory for chosen candidates
    RangeDomainComparison* d_chosen_candidates = nullptr;
    const size_t chosen_candidates_bytes = total_mappings * sizeof(RangeDomainComparison);
    const cudaError_t chosen_candidates_error = cudaMalloc(&d_chosen_candidates, chosen_candidates_bytes);
    if (chosen_candidates_error == cudaErrorMemoryAllocation) {
        cudaFree(d_reduced_pixels);
        throw std::runtime_error("CUDA OOM allocating chosen candidates: " + format_allocation_size(chosen_candidates_bytes));
    }

    int candidate_capacity;
    try {
        constexpr size_t max_launch_candidates = std::numeric_limits<int>::max() - (comparisonBlockSize - 1);
        const size_t budget = get_cuda_memory(cuda_user_suggestion_memory_usage);
        candidate_capacity = static_cast<int>(min(budget / sizeof(RangeDomainComparison), max_launch_candidates));
        if (domain_count > candidate_capacity / 8) {
            throw std::runtime_error("Comparison buffer budget cannot hold one complete range");
        }
    } catch (...) {
        cudaFree(d_chosen_candidates);
        cudaFree(d_reduced_pixels);
        throw;
    }

    const int total_domains = static_cast<int>(domain_count);
    const int candidates_per_range = total_domains * 8;
    const int ranges_per_batch = candidate_capacity / candidates_per_range;

    // One thread computes one pixel of the reduced domain. Since the reduced
    // domain has the range block's dimensions, use one thread per range pixel.
    dim3 domainReductionBlockSize(rbd, rbd);   

    // One block handles one domain; cover all domains in the image.
    dim3 domainReductionGridSize(domain_cols, domain_rows);
    domain_reduction_kernel<<<domainReductionGridSize, domainReductionBlockSize>>>(d_pixels, d_reduced_pixels, rbd, dbd, image_height, image_width);


    for (int batch_start_range = 0; batch_start_range < total_mappings;) {
        const int ranges_in_batch = min(ranges_per_batch, total_mappings - batch_start_range);
        const int batch_size = ranges_in_batch * candidates_per_range;

        // Allocate memory for the current batch of comparisons and selections
        RangeDomainComparison* d_comparisons = nullptr;
        const size_t comparison_bytes = batch_size * sizeof(RangeDomainComparison);
        const cudaError_t comparison_error = cudaMalloc(&d_comparisons, comparison_bytes);
        if (comparison_error == cudaErrorMemoryAllocation) {
            cudaFree(d_chosen_candidates);
            cudaFree(d_reduced_pixels);
            throw std::runtime_error("CUDA OOM allocating comparison batch: " + format_allocation_size(comparison_bytes));
        }

        // Launch the comparison kernel for the current batch
        const dim3 comparisonGridSize = (batch_size + comparisonBlockSize - 1) / comparisonBlockSize;

        comparison_kernel<<<comparisonGridSize, comparisonBlockSize>>>(
            d_pixels, d_reduced_pixels, d_comparisons, batch_start_range, batch_size, rbd, dbd, image_height, image_width
        );

        // Select one winner per range in the batch.
        const dim3 selectionGridSize = (ranges_in_batch + comparisonBlockSize - 1) / comparisonBlockSize;
        const dim3 selectionBlockSize = comparisonBlockSize;

        candidate_selection_kernel<<<selectionGridSize, selectionBlockSize>>>(
            total_mappings, total_domains, d_comparisons, d_chosen_candidates, ranges_in_batch, batch_size
        );

        cudaFree(d_comparisons); // Free the memory for the current batch of comparisons
        batch_start_range += ranges_in_batch;
    }

    // Copy the chosen candidates back to the host and build the final fractal mappings
    RangeDomainComparison* h_chosen_candidates = new RangeDomainComparison[total_mappings];
    cudaMemcpy(h_chosen_candidates, d_chosen_candidates, total_mappings * sizeof(RangeDomainComparison), cudaMemcpyDeviceToHost);

    for (int i = 0; i < total_mappings; ++i) {
        int range_x, range_y, domain_x, domain_y;
        int ranges_per_row = image_width / rbd;
        range_x = (h_chosen_candidates[i].range_block_index / ranges_per_row) * rbd;
        range_y = (h_chosen_candidates[i].range_block_index % ranges_per_row) * rbd;

        int domains_per_row = image_width / dbd;
        domain_x = (h_chosen_candidates[i].domain_block_index / domains_per_row) * dbd;
        domain_y = (h_chosen_candidates[i].domain_block_index % domains_per_row) * dbd;

        h_mappings[i] = FractalMapping(range_x, range_y, domain_x, domain_y, h_chosen_candidates[i].scale, h_chosen_candidates[i].offset, static_cast<TransformationType>(h_chosen_candidates[i].transformation_index));
    }

    cudaFree(d_reduced_pixels);
    cudaFree(d_chosen_candidates);
    delete[] h_chosen_candidates;


}
