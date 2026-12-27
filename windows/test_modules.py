"""Smoke-test the selected build without importing a different installed extension."""

import io
import json
import subprocess
import sys
import tempfile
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

with tempfile.TemporaryDirectory(prefix="写真 中文 한국어 Été Привет عربي 📷 ") as directory:
    model = Path(directory)
    iteration = model / "point_cloud/iteration_1"
    iteration.mkdir(parents=True)
    (iteration / "point_cloud.ply").touch()
    (model / "point_cloud/別のフォルダー").mkdir()
    (model / "config.json").write_text('{"eval": false, "compact_box_mult": 0.25}', encoding="utf-8")
    cameras = [dict(id=i, img_name=f"撮影 📷 {i+1}", position=[i, 0, 0], rotation=np.eye(3).tolist(),
                    fx=1, fy=1, width=2, height=2) for i in range(2)]
    (model / "cameras.json").write_text(json.dumps(cameras, ensure_ascii=False), encoding="utf-8")
    header = ["ply", "format binary_little_endian 1.0", "element vertex 1",
              *(f"property float {name}" for name in "xyz"),
              *(f"property uchar {name}" for name in ("red", "green", "blue")), "end_header", ""]
    (model / "input.ply").write_bytes("\r\n".join(header).encode("ascii") + bytes(15))
    subprocess.run([build / "test_paths.exe", model], check=True)
print(f"PASS: {build.name}, CUDA, PyTorch and threaded image decoding")
