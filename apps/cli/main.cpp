#include <iostream>
#include <string_view>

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
        std::cout << "Çevrim dışı CLI: hazır\n"
                     "Yerel bilgi motoru: bu derlemede yok\n"
                     "Yerel model: bu derlemede yok\n";
        return 0;
    }

    std::cerr << "Geçersiz komut veya argüman sayısı.\n" << usage;
    return 2;
}
