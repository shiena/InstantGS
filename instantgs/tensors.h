#pragma once
#include <ATen/core/Tensor.h>
#include <array>
#include <cstdint>
#include "common/formats.h"

namespace instantgs {
struct GaussianParameters;
constexpr at::ScalarType renderImageDtype(FORWARD::Variant variant)
{
	return variant == FORWARD::Variant::kRenderFP16 ? at::kHalf : at::kByte;
}

struct Camera;
struct ForwardScratch;

template <FORWARD::Variant VARIANT>
at::Tensor renderForward(const at::Tensor& background, const GaussianParameters& parameters,
	const Camera& camera, int degree, float compact_box_mult,
	ForwardScratch& scratch, const at::Tensor& out, float depth_scale);
}

void ReserveStateBufferCUDA(at::Tensor& buffer, const int64_t n, const char* field);
int64_t StateBufferBytesCUDA();
