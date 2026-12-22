#include <cassert>
#include <iostream>
#include <string>
#include <string_view>

#include "utf8_codec.hpp"

int main() {
    using bitech::utf8::from_utf16;
    using bitech::utf8::to_utf16;
    using bitech::utf8::valid_prefix_len;

    // 1. ASCII round-trip
    {
        const std::string s = "Merhaba dunya 123";
        assert(valid_prefix_len(s) == s.size());
        assert(from_utf16(to_utf16(s)) == s);
    }

    // 2. Turkish characters round-trip
    {
        const std::string tr = "Çağrı merkezi: ığüşöç İĞÜŞÖÇ — Acil yardım";
        assert(valid_prefix_len(tr) == tr.size());
        const auto u16 = to_utf16(tr);
        assert(from_utf16(u16) == tr);
    }

    // 3. Emoji (4-byte UTF-8 / UTF-16 surrogate pair) round-trip
    {
        const std::string emoji = "Su arıtma 💧🔥🚑 hazır!";
        assert(valid_prefix_len(emoji) == emoji.size());
        const auto u16 = to_utf16(emoji);
        assert(from_utf16(u16) == emoji);
    }

    // 4. Split 2-byte Turkish char ('ğ' = 0xC4 0x9F)
    {
        const std::string partial = std::string("a\xC4", 2);
        assert(valid_prefix_len(partial) == 1);
        const std::string complete = std::string("a\xC4\x9F", 3);
        assert(valid_prefix_len(complete) == 3);
    }

    // 5. Split 4-byte emoji ('💧' = 0xF0 0x9F 0x92 0xA7)
    {
        const std::string p1 = std::string("ok\xF0", 3);
        const std::string p2 = std::string("ok\xF0\x9F", 4);
        const std::string p3 = std::string("ok\xF0\x9F\x92", 5);
        const std::string p4 = std::string("ok\xF0\x9F\x92\xA7", 6);
        assert(valid_prefix_len(p1) == 2);
        assert(valid_prefix_len(p2) == 2);
        assert(valid_prefix_len(p3) == 2);
        assert(valid_prefix_len(p4) == 6);
        assert(from_utf16(to_utf16(p4)) == p4);
    }

    // 6. Malformed UTF-8 replaced with U+FFFD rather than crashing
    {
        const std::string bad = std::string("x\xFF\xFEy", 4);
        const auto u16 = to_utf16(bad);
        assert(u16.size() == 4);
        assert(u16[1] == 0xFFFD);
        assert(u16[2] == 0xFFFD);
    }

    std::cout << "utf8_codec tests passed\n";
    return 0;
}
