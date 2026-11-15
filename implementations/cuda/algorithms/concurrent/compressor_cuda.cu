


#include "compressor_cuda.cuh"
#include <cmath>
#include <cstdint>


__global__ void compression_kernel(
    const uint8_t *d_pixels,
    const FractalMapping *d_mappings,
    int total_mappings,
    int rbd,
    int dbd,
    int image_height,
    int image_width
        ){

}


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
        const FractalMapping *d_mappings, 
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
    dim3 blockSize(rbd, rbd);
    // One block handles one domain; cover all domains in the image.
    const int domain_rows = image_height / dbd;
    const int domain_cols = image_width / dbd;
    dim3 gridSize(domain_cols, domain_rows);

    domain_reduction_kernel<<<gridSize, blockSize>>>(d_pixels, d_reduced_pixels, rbd, dbd, image_height, image_width);

}
