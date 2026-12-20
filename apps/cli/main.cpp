#include <array>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <string>
#include <string_view>

namespace fs = std::filesystem;

namespace {
bool has_prefix(const fs::path& path, const char* magic, std::size_t length) {
    std::ifstream file(path, std::ios::binary);
    if (!file) return false;
    std::array<char, 16> buffer{};
    file.read(buffer.data(), static_cast<std::streamsize>(length));
    return static_cast<std::size_t>(file.gcount()) == length &&
           std::memcmp(buffer.data(), magic, length) == 0;
}

int run_doctor() {
    std::cout << "Çevrim dışı CLI: hazır\n";

    const fs::path db_path = "BiTech/knowledge.db";
    if (fs::is_regular_file(db_path)) {
        const auto size = fs::file_size(db_path);
        const bool valid_sqlite = has_prefix(db_path, "SQLite format 3\0", 16);
        std::cout << "Yerel bilgi paketi (" << db_path.string() << "): "
                  << (valid_sqlite ? "SQLite başlığı geçerli" : "geçersiz başlık")
                  << " (" << size << " bayt)\n";
    } else {
        std::cout << "Yerel bilgi paketi: bulunamadı (" << db_path.string() << ")\n";
    }

    bool found_model = false;
    const fs::path models_dir = "models";
    if (fs::is_directory(models_dir)) {
        for (const auto& entry : fs::directory_iterator(models_dir)) {
            if (!entry.is_regular_file() || entry.path().extension() != ".gguf") continue;
            found_model = true;
            const auto size = entry.file_size();
            const bool valid_gguf = has_prefix(entry.path(), "GGUF", 4);
            std::cout << "Yerel model (" << entry.path().filename().string() << "): "
                      << (valid_gguf ? "GGUF başlığı geçerli" : "geçersiz başlık")
                      << " (" << size << " bayt)\n";
        }
    }
    if (!found_model) {
        std::cout << "Yerel model: models/ altında GGUF dosyası bulunamadı\n";
    }
    return 0;
}
}  // namespace

int main(int argc, char* argv[]) {
    constexpr std::string_view usage = "Kullanım: bi-tech [--help | --version | doctor]\n";
    const std::string_view command = argc == 2 ? argv[1] : "";

    if (argc == 1 || command == "--help") {
        std::cout << usage;
        return 0;
    }
    if (command == "--version") {
        std::cout << "Bi-Tech " << BITECH_VERSION << '\n';
        return 0;
    }
    if (command == "doctor") {
        return run_doctor();
    }

    std::cerr << "Geçersiz komut veya argüman sayısı.\n" << usage;
    return 2;
}
