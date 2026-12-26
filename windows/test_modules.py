"""Smoke-test the selected build without importing a different installed extension."""

import io
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np
from PIL import Image

build = Path(sys.argv[1]).resolve()
sys.path.insert(0, str(build))
import instantgs_cuda_context
import instantgs_image_loader

instantgs_cuda_context.retain_cuda_context(0)
import torch
import _instantgs

for module in (instantgs_cuda_context, instantgs_image_loader, _instantgs):
    assert Path(module.__file__).resolve().parent == build, module.__file__
assert _instantgs.SH_REST_VALUES == 45
assert torch.cuda.is_available()


def check_image(fmt):
    data = io.BytesIO()
    image = Image.new("RGB", (13, 39), (189, 107, 25))
    image.save(data, format=fmt)
    encoded = np.frombuffer(data.getvalue(), dtype=np.uint8)
    target = np.empty((3, 39, 13), dtype=np.uint8)
    decode = instantgs_image_loader.decode_image
    assert decode(encoded, target)
    np.testing.assert_allclose(target, np.asarray(image).transpose(2, 0, 1), atol=2)
    assert not decode(encoded, np.empty((3, 5, 7), dtype=np.uint8))
    assert not decode(encoded[:4], target)


with ThreadPoolExecutor(2) as workers:
    list(workers.map(check_image, ["PNG", "JPEG"]))
print(f"PASS: {build.name}, CUDA, PyTorch and threaded image decoding")
