#pragma once

#include <filesystem>
#include <string>
#include <system_error>

#ifdef _WIN32
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#endif

namespace igs {

// Model names and the public renderer interface use UTF-8 on every platform.
inline std::filesystem::path native_path(const std::string& text) {
#if defined(__cpp_char8_t)
    return std::filesystem::path(std::u8string(text.begin(), text.end()));
#else
    return std::filesystem::u8path(text);
#endif
}

inline std::string path_utf8(const std::filesystem::path& path) {
    auto bytes = path.u8string();
    return {bytes.begin(), bytes.end()};
}

inline std::filesystem::path executable_directory() {
#ifdef _WIN32
    std::wstring buffer(512, L'\0');
    for (;;) {
        auto length = GetModuleFileNameW(nullptr, buffer.data(), static_cast<DWORD>(buffer.size()));
        if (!length) throw std::system_error(GetLastError(), std::system_category());
        if (length < buffer.size()) return std::filesystem::path(buffer.substr(0, length)).parent_path();
        buffer.resize(buffer.size() * 2);
    }
#else
    return std::filesystem::read_symlink("/proc/self/exe").parent_path();
#endif
}

} // namespace igs
