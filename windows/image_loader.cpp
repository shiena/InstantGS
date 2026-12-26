#define PY_SSIZE_T_CLEAN
#include <Python.h>
#include <windows.h>
#include <wincodec.h>
#include <wrl/client.h>
#include <climits>
#include <vector>

namespace
{
struct Apartment
{
	HRESULT status = CoInitializeEx(nullptr, COINIT_MULTITHREADED);
	~Apartment() { if (SUCCEEDED(status)) CoUninitialize(); }
};

bool decode(BYTE* data, UINT size, BYTE* out, UINT width, UINT height)
{
	Apartment com;
	if (FAILED(com.status) && com.status != RPC_E_CHANGED_MODE)
		return false;
	using Microsoft::WRL::ComPtr;
	ComPtr<IWICImagingFactory> factory;
	ComPtr<IWICStream> input;
	ComPtr<IWICBitmapDecoder> decoder;
	ComPtr<IWICBitmapFrameDecode> frame;
	ComPtr<IWICFormatConverter> rgb;
	UINT w = 0, h = 0;
	if (FAILED(CoCreateInstance(CLSID_WICImagingFactory, nullptr, CLSCTX_INPROC_SERVER,
		IID_PPV_ARGS(factory.GetAddressOf()))) ||
		FAILED(factory->CreateStream(input.GetAddressOf())) ||
		FAILED(input->InitializeFromMemory(data, size)) ||
		FAILED(factory->CreateDecoderFromStream(input.Get(), nullptr, WICDecodeMetadataCacheOnDemand, decoder.GetAddressOf())) ||
		FAILED(decoder->GetFrame(0, frame.GetAddressOf())) ||
		FAILED(frame->GetSize(&w, &h)) || w != width || h != height ||
		FAILED(factory->CreateFormatConverter(rgb.GetAddressOf())) ||
		FAILED(rgb->Initialize(frame.Get(), GUID_WICPixelFormat24bppRGB, WICBitmapDitherTypeNone,
			nullptr, 0, WICBitmapPaletteTypeCustom)))
		return false;

	// Decode in bands to avoid a full-size RGB copy per worker.
	const UINT band = 32;
	std::vector<BYTE> rows(width * 3 * (height < band ? height : band));
	const size_t plane = size_t(width) * height;
	for (UINT y = 0; y < height; y += band)
	{
		const UINT count = height - y < band ? height - y : band;
		WICRect rect{0, int(y), int(width), int(count)};
		if (FAILED(rgb->CopyPixels(&rect, width * 3, count * width * 3, rows.data())))
			return false;
		for (size_t i = 0; i < count * width; ++i)
		{
			const size_t pixel = size_t(y) * width + i;
			out[pixel] = rows[i * 3];
			out[plane + pixel] = rows[i * 3 + 1];
			out[2 * plane + pixel] = rows[i * 3 + 2];
		}
	}
	return true;
}

PyObject* decodeImage(PyObject*, PyObject* args)
{
	Py_buffer file{}, output{};
	PyObject* array = nullptr;
	if (!PyArg_ParseTuple(args, "y*O:decode_image", &file, &array))
		return nullptr;
	if (PyObject_GetBuffer(array, &output, PyBUF_WRITABLE | PyBUF_C_CONTIGUOUS) != 0)
	{
		PyBuffer_Release(&file);
		return nullptr;
	}
	bool ok = false;
	if (file.len > 0 && file.len <= UINT_MAX && output.ndim == 3 && output.itemsize == 1 &&
		output.shape[0] == 3 && output.shape[1] > 0 && output.shape[1] <= INT_MAX &&
		output.shape[2] > 0 && output.shape[2] <= INT_MAX && output.len <= UINT_MAX &&
		output.shape[1] <= output.len / 3 &&
		output.len == 3 * output.shape[1] * output.shape[2])
	{
		Py_BEGIN_ALLOW_THREADS
		try
		{
			ok = decode(static_cast<BYTE*>(file.buf), UINT(file.len), static_cast<BYTE*>(output.buf),
				UINT(output.shape[2]), UINT(output.shape[1]));
		}
		catch (...) { ok = false; }
		Py_END_ALLOW_THREADS
	}
	PyBuffer_Release(&file);
	PyBuffer_Release(&output);
	return PyBool_FromLong(ok);
}

PyMethodDef methods[] = {{"decode_image", decodeImage, METH_VARARGS, nullptr}, {}};
PyModuleDef module = {PyModuleDef_HEAD_INIT, "instantgs_image_loader", nullptr, -1, methods};
}

PyMODINIT_FUNC PyInit_instantgs_image_loader()
{
	return PyModule_Create(&module);
}
