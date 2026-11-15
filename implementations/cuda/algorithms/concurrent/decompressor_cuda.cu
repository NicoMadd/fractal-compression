#include "decompressor_cuda.cuh"
#include <cstdint>
#include <cuda_runtime.h>

__global__ void decompression_kernel(
    const FractalMapping* d_mappings,
    const uint8_t* d_img,
    uint8_t* d_next,
    int width,
    int height,
    int domainSize,
    int rangeSize) {
   
  
    int ratio = domainSize / rangeSize;
    int mapping_idx = blockIdx.x;
    int pixelX = threadIdx.y;
    int pixelY = threadIdx.x;


    const FractalMapping fm = d_mappings[mapping_idx];

    uint8_t pixel1 = d_img[(fm.domain_x + pixelX * ratio ) * width + fm.domain_y + pixelY * ratio];
    uint8_t pixel2 = d_img[(fm.domain_x + pixelX * ratio ) * width + fm.domain_y + pixelY * ratio + 1];
    uint8_t pixel3 = d_img[(fm.domain_x + pixelX * ratio ) * width + fm.domain_y + pixelY * ratio + width];
    uint8_t pixel4 = d_img[(fm.domain_x + pixelX * ratio ) * width + fm.domain_y + pixelY * ratio + width + 1];
    
    // FIXME: This should be adapted to n ratio not just 2x2; 
    float avg = ( pixel1 + pixel2 + pixel3 + pixel4 ) / 4; 

   
    int finalPixelX=pixelX, finalPixelY=pixelY;

    switch (fm.transformation_type) {
        case ROTATION_CW_90:
            finalPixelX = pixelY;
            finalPixelY = rangeSize - pixelX - 1;
            break;
        case ROTATION_CW_180:
            finalPixelX = rangeSize - 1 - pixelX;
            finalPixelY = rangeSize - 1 - pixelY;
            break;
        case ROTATION_CCW_90:
            finalPixelX = rangeSize - pixelY - 1;
            finalPixelY = pixelX;
            break;
        case REFLECTION_HZ:
            finalPixelX = pixelX;
            finalPixelY = rangeSize - 1 - pixelY;
            break;
        case REFLECTION_VC:
            finalPixelX = rangeSize - 1 - pixelX;
            finalPixelY = pixelY;
            break;
        case REFLECTION_FD:
            finalPixelX = pixelY;
            finalPixelY = pixelX;
            break;
        case REFLECTION_SD:
            finalPixelX = rangeSize - 1 - pixelY;
            finalPixelY = rangeSize - 1 - pixelX;
            break;
        case IDENTITY:
        default:
            // Nothing to change. IDENTITY applied 
            break;
            
    }


    d_next[(fm.range_x + finalPixelX ) * width + fm.range_y + finalPixelY] = max(min(avg * fm.s + fm.o, 255.0f), 0.0f);


}


void launch_decompression_kernel(
    const FractalMapping* d_mappings,
    int num_mappings,
    const uint8_t* d_img,
    uint8_t* d_next,
    int width,
    int height,
    int domainSize,
    int rangeSize) {
    decompression_kernel<<<num_mappings, dim3(rangeSize, rangeSize)>>>(
        d_mappings, d_img, d_next, width, height, domainSize, rangeSize);
    cudaDeviceSynchronize();
}
