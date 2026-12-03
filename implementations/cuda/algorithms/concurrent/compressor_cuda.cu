


#include "compressor_cuda.cuh"
#include <cstdint>
#include <cfloat>



struct RangeDomainComparison {
    int range_block_index;
    int domain_block_index;
    int transformation_index;
    float error;
    float scale;
    float offset;
};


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
    int total_mappings,
    int total_candidates,
    int rbd,
    int dbd,
    int image_height,
    int image_width
        ){

    int candidate_index = blockIdx.x * blockDim.x + threadIdx.x;

    if (candidate_index >= total_candidates) {
        return; // Out of bounds, exit the kernel.
    }


    int total_domains = (image_height / dbd) * (image_width / dbd);

    int range_index = candidate_index / (total_domains * 8);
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

    // Store the results in the d_comparisons array at the appropriate index.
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

__global__ void candidate_selection_kernel(const int total_mappings, const int total_domains, RangeDomainComparison* d_comparisons, RangeDomainComparison* d_chosen_candidates) {

    int mapping_index = blockIdx.x * blockDim.x + threadIdx.x;

    if (mapping_index >= total_mappings) {
        return; // Out of bounds, exit the kernel.
    }

    // loop over all domains and transformations to find the best candidate for this range block
    RangeDomainComparison best_candidate;
    best_candidate.error = FLT_MAX; // Initialize with a large error

    for (int domain_index = 0; domain_index < total_domains; ++domain_index) {
        for (int transformation_index = 0; transformation_index < 8; ++transformation_index) {
            int candidate_index = mapping_index * total_domains * 8 + domain_index * 8 + transformation_index;
            RangeDomainComparison current_candidate = d_comparisons[candidate_index];

            if (current_candidate.error < best_candidate.error) {
                best_candidate = current_candidate;
            }
        }
    }

    // Store the best candidate for this range block
    d_chosen_candidates[mapping_index] = best_candidate;
    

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
 */
void launch_compression_kernel(
        const uint8_t *d_pixels, 
        FractalMapping *h_mappings, 
        int total_mappings,
        int rbd, 
        int dbd, 
        int image_height, 
        int image_width){

    // Allocate reduced domain blocks
    //
    // Total size is total reduced blocks which is the same as total_mappings
    // times range_block_size which is rbd square as long as we keep square sized blocks.
    
    uint8_t* d_reduced_pixels = nullptr;

    cudaMalloc(&d_reduced_pixels, image_height * image_width);


    // One thread computes one pixel of the reduced domain. Since the reduced
    // domain has the range block's dimensions, use one thread per range pixel.
    dim3 domainReductionBlockSize(rbd, rbd);   
    
    // One block handles one domain; cover all domains in the image.
    const int domain_rows = image_height / dbd;
    const int domain_cols = image_width / dbd;
    dim3 domainReductionGridSize(domain_cols, domain_rows);

    domain_reduction_kernel<<<domainReductionGridSize, domainReductionBlockSize>>>(d_pixels, d_reduced_pixels, rbd, dbd, image_height, image_width);


    const int total_domains = domain_rows * domain_cols;
    const int total_candidates = total_mappings * total_domains * 8;
    const int comparisonBlockSize = 1024;
    const dim3 comparisonGridSize = (total_candidates + comparisonBlockSize - 1) / comparisonBlockSize;

    // Allocate memory for comparisons and chosen candidates
    RangeDomainComparison* d_comparisons = nullptr;
    RangeDomainComparison* d_chosen_candidates = nullptr;
    cudaMalloc(&d_comparisons, total_candidates * sizeof(RangeDomainComparison));
    cudaMalloc(&d_chosen_candidates, total_mappings * sizeof(RangeDomainComparison));

    // Launch the comparison kernel to compute errors for all range-domain pairs and transformations
    comparison_kernel<<<comparisonGridSize, comparisonBlockSize>>>(d_pixels, d_reduced_pixels, d_comparisons, total_mappings,total_candidates, rbd, dbd, image_height, image_width);

    // Launch the candidate selection kernel to find the best candidate for each range block
    const int selectionBlockSize = 256;
    const int selectionGridSize = (total_mappings + selectionBlockSize - 1) / selectionBlockSize;
    candidate_selection_kernel<<<selectionGridSize,selectionBlockSize>>>(total_mappings, total_domains, d_comparisons, d_chosen_candidates);


    // Copy the chosen candidates back to the host and build the final fractal mappings
    RangeDomainComparison* h_chosen_candidates = new RangeDomainComparison[total_mappings];
    cudaMemcpy(h_chosen_candidates, d_chosen_candidates, total_mappings * sizeof(RangeDomainComparison), cudaMemcpyDeviceToHost);

    for (int i = 0; i < total_mappings; ++i) {
        int range_x, range_y, domain_x, domain_y;
        int ranges_per_row = image_width / rbd;
        range_y = (h_chosen_candidates[i].range_block_index / ranges_per_row) * rbd;
        range_x = (h_chosen_candidates[i].range_block_index % ranges_per_row) * rbd;

        int domains_per_row = image_width / dbd;
        domain_y = (h_chosen_candidates[i].domain_block_index / domains_per_row) * dbd;
        domain_x = (h_chosen_candidates[i].domain_block_index % domains_per_row) * dbd;

        h_mappings[i] = FractalMapping(range_x, range_y, domain_x, domain_y, h_chosen_candidates[i].scale, h_chosen_candidates[i].offset, static_cast<TransformationType>(h_chosen_candidates[i].transformation_index));
    }

    cudaFree(d_reduced_pixels);
    cudaFree(d_comparisons);
    cudaFree(d_chosen_candidates);
    delete[] h_chosen_candidates;


}
