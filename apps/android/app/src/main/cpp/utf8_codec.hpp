#ifndef BITECH_UTF8_CODEC_HPP
#define BITECH_UTF8_CODEC_HPP

#include <cstdint>
#include <string>
#include <string_view>

namespace bitech::utf8 {

/// Returns the byte length of the prefix that ends on a complete UTF-8 character
/// boundary. Any incomplete trailing multi-byte sequence is excluded so partial
/// streaming callbacks never emit truncated characters.
inline std::size_t valid_prefix_len(std::string_view input) {
    if (input.empty()) return 0;

    // Inspect up to the last 3 bytes for an incomplete multi-byte lead sequence.
    const std::size_t max_back = input.size() < 4 ? input.size() : 4;
    for (std::size_t back = 1; back <= max_back; ++back) {
        const std::size_t idx = input.size() - back;
        const auto byte = static_cast<std::uint8_t>(input[idx]);
        if ((byte & 0x80) == 0) {
            // ASCII byte ends a complete character.
            return input.size();
        }
        if ((byte & 0xC0) == 0xC0) {
            std::size_t expected_len = 0;
            if ((byte & 0xE0) == 0xC0) expected_len = 2;
            else if ((byte & 0xF0) == 0xE0) expected_len = 3;
            else if ((byte & 0xF8) == 0xF0) expected_len = 4;
            else return idx;  // Invalid lead byte; exclude it.

            if (back < expected_len) {
                return idx;  // Incomplete multi-byte sequence at tail.
            }
            return input.size();
        }
        // Continuation byte (10xxxxxx); keep scanning backwards.
    }
    return input.size();
}

/// Decodes standard UTF-8 into UTF-16 (suitable for JNI NewString).
/// Replaces invalid byte sequences with U+FFFD and properly encodes
/// supplementary code points (emoji) as UTF-16 surrogate pairs.
inline std::u16string to_utf16(std::string_view input) {
    std::u16string out;
    out.reserve(input.size());
    std::size_t i = 0;
    while (i < input.size()) {
        const auto b0 = static_cast<std::uint8_t>(input[i]);
        char32_t cp = 0xFFFD;
        std::size_t advance = 1;

        if ((b0 & 0x80) == 0) {
            cp = b0;
            advance = 1;
        } else if ((b0 & 0xE0) == 0xC0 && i + 1 < input.size()) {
            const auto b1 = static_cast<std::uint8_t>(input[i + 1]);
            if ((b1 & 0xC0) == 0x80) {
                const char32_t decoded = ((b0 & 0x1F) << 6) | (b1 & 0x3F);
                if (decoded >= 0x80) {
                    cp = decoded;
                    advance = 2;
                }
            }
        } else if ((b0 & 0xF0) == 0xE0 && i + 2 < input.size()) {
            const auto b1 = static_cast<std::uint8_t>(input[i + 1]);
            const auto b2 = static_cast<std::uint8_t>(input[i + 2]);
            if ((b1 & 0xC0) == 0x80 && (b2 & 0xC0) == 0x80) {
                const char32_t decoded = ((b0 & 0x0F) << 12) | ((b1 & 0x3F) << 6) | (b2 & 0x3F);
                if (decoded >= 0x800 && !(decoded >= 0xD800 && decoded <= 0xDFFF)) {
                    cp = decoded;
                    advance = 3;
                }
            }
        } else if ((b0 & 0xF8) == 0xF0 && i + 3 < input.size()) {
            const auto b1 = static_cast<std::uint8_t>(input[i + 1]);
            const auto b2 = static_cast<std::uint8_t>(input[i + 2]);
            const auto b3 = static_cast<std::uint8_t>(input[i + 3]);
            if ((b1 & 0xC0) == 0x80 && (b2 & 0xC0) == 0x80 && (b3 & 0xC0) == 0x80) {
                const char32_t decoded =
                    ((b0 & 0x07) << 18) | ((b1 & 0x3F) << 12) | ((b2 & 0x3F) << 6) | (b3 & 0x3F);
                if (decoded >= 0x10000 && decoded <= 0x10FFFF) {
                    cp = decoded;
                    advance = 4;
                }
            }
        }

        if (cp <= 0xFFFF) {
            out.push_back(static_cast<char16_t>(cp));
        } else {
            const char32_t adjusted = cp - 0x10000;
            out.push_back(static_cast<char16_t>(0xD800 + (adjusted >> 10)));
            out.push_back(static_cast<char16_t>(0xDC00 + (adjusted & 0x3FF)));
        }
        i += advance;
    }
    return out;
}

/// Encodes UTF-16 (e.g. from JNI GetStringChars) into standard UTF-8.
inline std::string from_utf16(std::u16string_view input) {
    std::string out;
    out.reserve(input.size());
    std::size_t i = 0;
    while (i < input.size()) {
        char32_t cp = input[i++];
        if (cp >= 0xD800 && cp <= 0xDBFF && i < input.size()) {
            const char32_t low = input[i];
            if (low >= 0xDC00 && low <= 0xDFFF) {
                ++i;
                cp = 0x10000 + (((cp - 0xD800) << 10) | (low - 0xDC00));
            } else {
                cp = 0xFFFD;
            }
        } else if (cp >= 0xD800 && cp <= 0xDFFF) {
            cp = 0xFFFD;
        }

        if (cp <= 0x7F) {
            out.push_back(static_cast<char>(cp));
        } else if (cp <= 0x7FF) {
            out.push_back(static_cast<char>(0xC0 | (cp >> 6)));
            out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
        } else if (cp <= 0xFFFF) {
            out.push_back(static_cast<char>(0xE0 | (cp >> 12)));
            out.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F)));
            out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
        } else {
            out.push_back(static_cast<char>(0xF0 | (cp >> 18)));
            out.push_back(static_cast<char>(0x80 | ((cp >> 12) & 0x3F)));
            out.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F)));
            out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
        }
    }
    return out;
}

}  // namespace bitech::utf8

#endif  // BITECH_UTF8_CODEC_HPP
