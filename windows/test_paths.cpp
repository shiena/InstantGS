#include "model.h"
#include "paths.h"

#include <iostream>

int wmain(int argc, wchar_t** argv) try {
    if (argc != 2) return 2;
    auto folder = igs::load_model_folder(igs::path_utf8(argv[1]));
    if (!std::filesystem::is_regular_file(igs::native_path(folder.ply_path))) return 3;
    if (folder.train_cameras.front().name != "撮影 📷 1") return 4;
    return igs::load_points(folder.model_path + "/input.ply").size() == 1 ? 0 : 5;
} catch (const std::exception& error) {
    std::cerr << error.what() << '\n';
    return 1;
}
