#include <array>
#include <cstdlib>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <optional>
#include <string>
#include <string_view>
#include <system_error>
#include <vector>

namespace fs = std::filesystem;

namespace {
constexpr int EXIT_OK = 0;
constexpr int EXIT_DB_MISSING_OR_INACCESSIBLE = 1;
constexpr int EXIT_INVALID_ARGS = 2;
constexpr int EXIT_DB_CORRUPT = 3;

enum class HeaderStatus {
    Valid,
    InvalidHeader,
    Unreadable,
};

HeaderStatus check_prefix(const fs::path& path, const char* magic, std::size_t length) {
    std::ifstream file(path, std::ios::binary);
    if (!file.is_open()) return HeaderStatus::Unreadable;
    std::array<char, 16> buffer{};
    file.read(buffer.data(), static_cast<std::streamsize>(length));
    if (file.bad()) return HeaderStatus::Unreadable;
    if (static_cast<std::size_t>(file.gcount()) != length) return HeaderStatus::InvalidHeader;
    return std::memcmp(buffer.data(), magic, length) == 0
               ? HeaderStatus::Valid
               : HeaderStatus::InvalidHeader;
}

fs::path executable_dir(const char* argv0) {
    if (!argv0 || argv0[0] == '\0') return {};
    std::error_code ec;
    fs::path p(argv0);
    if (p.has_parent_path()) {
        auto abs = fs::absolute(p.parent_path(), ec);
        if (!ec) return abs;
    }
    return {};
}

struct DoctorOptions {
    std::optional<fs::path> db_path;
    std::optional<fs::path> models_dir;
};

fs::path resolve_db_path(const DoctorOptions& opts, const fs::path& exe_dir) {
    if (opts.db_path.has_value()) {
        return *opts.db_path;
    }
    if (const char* env_db = std::getenv("BITECH_DB_PATH"); env_db && env_db[0] != '\0') {
        return fs::path(env_db);
    }
    std::vector<fs::path> candidates = {
        fs::path("BiTech") / "knowledge.db",
    };
    if (!exe_dir.empty()) {
        candidates.push_back(exe_dir / "BiTech" / "knowledge.db");
        candidates.push_back(exe_dir / "knowledge.db");
    }
    std::error_code ec;
    for (const auto& candidate : candidates) {
        if (fs::exists(candidate, ec) && !ec) {
            return candidate;
        }
        ec.clear();
    }
    return candidates.front();
}

fs::path resolve_models_dir(const DoctorOptions& opts, const fs::path& exe_dir) {
    if (opts.models_dir.has_value()) {
        return *opts.models_dir;
    }
    if (const char* env_models = std::getenv("BITECH_MODELS_DIR"); env_models && env_models[0] != '\0') {
        return fs::path(env_models);
    }
    std::error_code ec;
    fs::path cwd_models("models");
    if (fs::is_directory(cwd_models, ec) && !ec) {
        return cwd_models;
    }
    ec.clear();
    if (!exe_dir.empty()) {
        fs::path rel_models = exe_dir / "models";
        if (fs::is_directory(rel_models, ec) && !ec) {
            return rel_models;
        }
    }
    return cwd_models;
}

int run_doctor(const DoctorOptions& opts, const fs::path& exe_dir) {
    std::cout << "Çevrim dışı CLI: hazır\n";

    const fs::path db_path = resolve_db_path(opts, exe_dir);
    std::error_code ec;
    const bool exists = fs::exists(db_path, ec);
    if (ec) {
        std::cerr << "Yerel bilgi paketi erişilemiyor (" << db_path.string() << "): "
                  << ec.message() << '\n';
        return EXIT_DB_MISSING_OR_INACCESSIBLE;
    }
    if (!exists) {
        std::cerr << "Yerel bilgi paketi: bulunamadı (" << db_path.string() << ")\n";
        return EXIT_DB_MISSING_OR_INACCESSIBLE;
    }
    const bool is_file = fs::is_regular_file(db_path, ec);
    if (ec || !is_file) {
        std::cerr << "Yerel bilgi paketi: okunabilir dosya değil (" << db_path.string() << ")\n";
        return EXIT_DB_MISSING_OR_INACCESSIBLE;
    }

    const auto size = fs::file_size(db_path, ec);
    if (ec) {
        std::cerr << "Yerel bilgi paketi boyutu okunamadı (" << db_path.string() << "): "
                  << ec.message() << '\n';
        return EXIT_DB_MISSING_OR_INACCESSIBLE;
    }

    int exit_code = EXIT_OK;
    switch (check_prefix(db_path, "SQLite format 3\0", 16)) {
        case HeaderStatus::Valid:
            std::cout << "Yerel bilgi paketi (" << db_path.string()
                      << "): SQLite başlığı geçerli (" << size << " bayt)\n";
            break;
        case HeaderStatus::InvalidHeader:
            std::cerr << "Yerel bilgi paketi (" << db_path.string()
                      << "): geçersiz başlık (" << size << " bayt)\n";
            exit_code = EXIT_DB_CORRUPT;
            break;
        case HeaderStatus::Unreadable:
            std::cerr << "Yerel bilgi paketi (" << db_path.string()
                      << "): dosya okunamadı\n";
            exit_code = EXIT_DB_MISSING_OR_INACCESSIBLE;
            break;
    }

    bool found_model = false;
    const fs::path models_dir = resolve_models_dir(opts, exe_dir);
    ec.clear();
    if (fs::is_directory(models_dir, ec) && !ec) {
        for (const auto& entry : fs::directory_iterator(models_dir, ec)) {
            if (ec) break;
            std::error_code entry_ec;
            if (!entry.is_regular_file(entry_ec) || entry_ec || entry.path().extension() != ".gguf") {
                continue;
            }
            found_model = true;
            const auto model_size = entry.file_size(entry_ec);
            const auto status = check_prefix(entry.path(), "GGUF", 4);
            const char* label = status == HeaderStatus::Valid
                                    ? "GGUF başlığı geçerli"
                                    : (status == HeaderStatus::InvalidHeader ? "geçersiz başlık" : "okunamadı");
            std::cout << "Yerel model (" << entry.path().filename().string() << "): "
                      << label << " (" << (entry_ec ? 0 : model_size) << " bayt)\n";
        }
    }
    if (!found_model) {
        std::cout << "Yerel model (isteğe bağlı): " << models_dir.string()
                  << " altında GGUF dosyası bulunamadı\n";
    }
    return exit_code;
}
}  // namespace

int main(int argc, char* argv[]) {
    constexpr std::string_view usage =
        "Kullanım:\n"
        "  bi-tech --help\n"
        "  bi-tech --version\n"
        "  bi-tech doctor [--db <yol>] [--models <dizin>]\n"
        "\n"
        "Arama sırası (bilgi paketi):\n"
        "  1. --db <yol>\n"
        "  2. BITECH_DB_PATH ortam değişkeni\n"
        "  3. ./BiTech/knowledge.db\n"
        "  4. <çalıştırılabilir_dizin>/BiTech/knowledge.db\n"
        "  5. <çalıştırılabilir_dizin>/knowledge.db\n"
        "\n"
        "Çıkış kodları (doctor):\n"
        "  0  Geçerli bilgi paketi (isteğe bağlı model eksik olabilir)\n"
        "  1  Bilgi paketi bulunamadı veya erişilemedi\n"
        "  2  Geçersiz komut veya argüman\n"
        "  3  Bilgi paketi bozuk veya geçersiz SQLite başlığı\n";

    if (argc == 1) {
        std::cout << usage;
        return EXIT_OK;
    }

    const std::string_view command = argv[1];
    if (command == "--help" && argc == 2) {
        std::cout << usage;
        return EXIT_OK;
    }
    if (command == "--version" && argc == 2) {
        std::cout << "Bi-Tech " << BITECH_VERSION << '\n';
        return EXIT_OK;
    }
    if (command == "doctor") {
        DoctorOptions opts;
        for (int i = 2; i < argc; ++i) {
            const std::string_view arg = argv[i];
            if (arg == "--db" && i + 1 < argc) {
                opts.db_path = fs::path(argv[++i]);
            } else if (arg == "--models" && i + 1 < argc) {
                opts.models_dir = fs::path(argv[++i]);
            } else if (arg.rfind("--db=", 0) == 0 && arg.size() > 5) {
                opts.db_path = fs::path(std::string(arg.substr(5)));
            } else if (arg.rfind("--models=", 0) == 0 && arg.size() > 9) {
                opts.models_dir = fs::path(std::string(arg.substr(9)));
            } else {
                std::cerr << "Geçersiz doctor argümanı: " << arg << '\n' << usage;
                return EXIT_INVALID_ARGS;
            }
        }
        return run_doctor(opts, executable_dir(argv[0]));
    }

    std::cerr << "Geçersiz komut veya argüman sayısı.\n" << usage;
    return EXIT_INVALID_ARGS;
}
