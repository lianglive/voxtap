// VoxTap for Windows — select text, tap once, hear it stream instantly. Tap again to stop.
// Zero third-party dependencies. Pure Win32 C++17 + WinHTTP + WaveOut + SAPI. MIT License.

#include "VoicesAndL10n.h"

#include <algorithm>
#include <atomic>
#include <cctype>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <functional>
#include <iomanip>
#include <iostream>
#include <memory>
#include <mutex>
#include <regex>
#include <sstream>
#include <string>
#include <thread>
#include <vector>

#ifndef VOXTAP_CORE_TEST
#define NOMINMAX
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <commctrl.h>
#include <dwmapi.h>
#include <mmsystem.h>
#include <objbase.h>
#include <shellapi.h>
#include <shlobj.h>
#include <winhttp.h>
#endif

namespace voxtap {

static constexpr const char* kAppVersion = "1.1.0";

// MARK: - String & Codec Utilities

static inline std::string trim(const std::string& s) {
    size_t a = 0, b = s.size();
    while (a < b && std::isspace(static_cast<unsigned char>(s[a]))) ++a;
    while (b > a && std::isspace(static_cast<unsigned char>(s[b - 1]))) --b;
    return s.substr(a, b - a);
}

static inline std::string toLower(const std::string& s) {
    std::string out = s;
    for (char& c : out) if (c >= 'A' && c <= 'Z') c = char(c - 'A' + 'a');
    return out;
}

static inline double snapSpeed(double raw) {
    if (!std::isfinite(raw)) return 1.3;
    double c = std::min(2.0, std::max(1.0, raw));
    return std::round(c * 100.0) / 100.0;
}

static inline std::string formatSpeed(double v) {
    char buf[32];
    std::snprintf(buf, sizeof(buf), "%.2f\xC3\x97", snapSpeed(v));
    return buf;
}

static inline std::string jsonEscape(const std::string& s) {
    std::string out;
    out.reserve(s.size() + 16);
    for (unsigned char c : s) {
        switch (c) {
            case '"':  out += "\\\""; break;
            case '\\': out += "\\\\"; break;
            case '\b': out += "\\b"; break;
            case '\f': out += "\\f"; break;
            case '\n': out += "\\n"; break;
            case '\r': out += "\\r"; break;
            case '\t': out += "\\t"; break;
            default:
                if (c < 0x20) {
                    char buf[8];
                    std::snprintf(buf, sizeof(buf), "\\u%04x", c);
                    out += buf;
                } else {
                    out.push_back(static_cast<char>(c));
                }
        }
    }
    return out;
}

static inline void appendUTF8(std::string& out, uint32_t cp) {
    if (cp <= 0x7F) {
        out.push_back(char(cp));
    } else if (cp <= 0x7FF) {
        out.push_back(char(0xC0 | (cp >> 6)));
        out.push_back(char(0x80 | (cp & 0x3F)));
    } else if (cp <= 0xFFFF) {
        out.push_back(char(0xE0 | (cp >> 12)));
        out.push_back(char(0x80 | ((cp >> 6) & 0x3F)));
        out.push_back(char(0x80 | (cp & 0x3F)));
    } else {
        out.push_back(char(0xF0 | (cp >> 18)));
        out.push_back(char(0x80 | ((cp >> 12) & 0x3F)));
        out.push_back(char(0x80 | ((cp >> 6) & 0x3F)));
        out.push_back(char(0x80 | (cp & 0x3F)));
    }
}

static inline bool extractJsonString(const std::string& json, const std::string& key, std::string& out, size_t startPos = 0) {
    std::string needle = "\"" + key + "\"";
    size_t pos = json.find(needle, startPos);
    if (pos == std::string::npos) return false;
    pos = json.find(':', pos + needle.size());
    if (pos == std::string::npos) return false;
    ++pos;
    while (pos < json.size() && std::isspace(static_cast<unsigned char>(json[pos]))) ++pos;
    if (pos >= json.size() || json[pos] != '"') return false;
    ++pos;
    std::string res;
    while (pos < json.size()) {
        char c = json[pos++];
        if (c == '"') { out = res; return true; }
        if (c == '\\' && pos < json.size()) {
            char e = json[pos++];
            switch (e) {
                case '"':  res.push_back('"'); break;
                case '\\': res.push_back('\\'); break;
                case '/':  res.push_back('/'); break;
                case 'b':  res.push_back('\b'); break;
                case 'f':  res.push_back('\f'); break;
                case 'n':  res.push_back('\n'); break;
                case 'r':  res.push_back('\r'); break;
                case 't':  res.push_back('\t'); break;
                case 'u':
                    if (pos + 4 <= json.size()) {
                        uint32_t cp = std::strtoul(json.substr(pos, 4).c_str(), nullptr, 16);
                        pos += 4;
                        appendUTF8(res, cp);
                    }
                    break;
                default: res.push_back(e); break;
            }
        } else {
            res.push_back(c);
        }
    }
    return false;
}

static inline bool extractJsonNumber(const std::string& json, const std::string& key, double& out, size_t startPos = 0) {
    std::string needle = "\"" + key + "\"";
    size_t pos = json.find(needle, startPos);
    if (pos == std::string::npos) return false;
    pos = json.find(':', pos + needle.size());
    if (pos == std::string::npos) return false;
    ++pos;
    while (pos < json.size() && std::isspace(static_cast<unsigned char>(json[pos]))) ++pos;
    if (pos >= json.size()) return false;
    char* endp = nullptr;
    double v = std::strtod(json.c_str() + pos, &endp);
    if (endp == json.c_str() + pos) return false;
    out = v;
    return true;
}

static inline bool extractJsonBool(const std::string& json, const std::string& key, bool& out, size_t startPos = 0) {
    std::string needle = "\"" + key + "\"";
    size_t pos = json.find(needle, startPos);
    if (pos == std::string::npos) return false;
    pos = json.find(':', pos + needle.size());
    if (pos == std::string::npos) return false;
    ++pos;
    while (pos < json.size() && std::isspace(static_cast<unsigned char>(json[pos]))) ++pos;
    if (json.compare(pos, 4, "true") == 0) { out = true; return true; }
    if (json.compare(pos, 5, "false") == 0) { out = false; return true; }
    return false;
}

static inline std::vector<uint8_t> decodeBase64(const std::string& in) {
    static const int8_t T[256] = {
        -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,
        -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,
        -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,62,-1,-1,-1,63,
        52,53,54,55,56,57,58,59,60,61,-1,-1,-1,-1,-1,-1,
        -1, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9,10,11,12,13,14,
        15,16,17,18,19,20,21,22,23,24,25,-1,-1,-1,-1,-1,
        -1,26,27,28,29,30,31,32,33,34,35,36,37,38,39,40,
        41,42,43,44,45,46,47,48,49,50,51,-1,-1,-1,-1,-1,
        -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,
        -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,
        -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,
        -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,
        -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,
        -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,
        -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,
        -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1
    };
    std::vector<uint8_t> out;
    out.reserve((in.size() * 3) / 4);
    int val = 0, valb = -8;
    for (unsigned char c : in) {
        if (c == '=') break;
        int d = T[c];
        if (d == -1) continue;
        val = (val << 6) + d;
        valb += 6;
        if (valb >= 0) {
            out.push_back(uint8_t((val >> valb) & 0xFF));
            valb -= 8;
        }
    }
    return out;
}

static inline std::vector<uint8_t> decodeHex(const std::string& hex) {
    if (hex.empty() || (hex.size() & 1)) return {};
    auto nib = [](unsigned char c) -> int {
        if (c >= '0' && c <= '9') return c - '0';
        if (c >= 'A' && c <= 'F') return c - 'A' + 10;
        if (c >= 'a' && c <= 'f') return c - 'a' + 10;
        return -1;
    };
    std::vector<uint8_t> out;
    out.reserve(hex.size() / 2);
    for (size_t i = 0; i < hex.size(); i += 2) {
        int hi = nib(hex[i]), lo = nib(hex[i + 1]);
        if (hi < 0 || lo < 0) return {};
        out.push_back(uint8_t((hi << 4) | lo));
    }
    return out;
}

// MARK: - Config Schema

enum class Provider { OpenAI, XAI, Volcengine, MiniMax, Gemini, CLI };

static inline std::string providerToStr(Provider p) {
    switch (p) {
        case Provider::OpenAI:     return "openai";
        case Provider::XAI:        return "xai";
        case Provider::Volcengine: return "volcengine";
        case Provider::MiniMax:    return "minimax";
        case Provider::Gemini:     return "gemini";
        case Provider::CLI:        return "cli";
    }
    return "openai";
}

static inline Provider providerFromStr(const std::string& s) {
    if (s == "xai") return Provider::XAI;
    if (s == "volcengine") return Provider::Volcengine;
    if (s == "minimax") return Provider::MiniMax;
    if (s == "gemini") return Provider::Gemini;
    if (s == "cli") return Provider::CLI;
    return Provider::OpenAI;
}

struct VoiceProfile {
    std::string id;
    std::string name;
    Provider provider = Provider::OpenAI;
    std::string url = "https://api.openai.com/v1/audio/speech";
    std::string apiKey;
    std::string model = "gpt-4o-mini-tts";
    std::string voice = "coral";
    std::string command;

    bool isReady() const {
        auto ok = [](const std::string& s) { return !trim(s).empty(); };
        switch (provider) {
            case Provider::OpenAI: {
                std::string u = toLower(trim(url));
                bool http = (u.rfind("http://", 0) == 0 || u.rfind("https://", 0) == 0);
                if (!http || !ok(model) || !ok(voice)) return false;
                bool local = (u.find("127.0.0.1") != std::string::npos || u.find("localhost") != std::string::npos ||
                              u.find("192.168.") != std::string::npos || u.find("10.") != std::string::npos);
                return local || ok(apiKey);
            }
            case Provider::XAI:        return ok(apiKey) && ok(voice);
            case Provider::Volcengine: return ok(apiKey) && ok(voice);
            case Provider::MiniMax:    return ok(apiKey) && ok(model) && ok(voice);
            case Provider::Gemini:     return ok(apiKey) && ok(model) && ok(voice);
            case Provider::CLI:        return ok(command);
        }
        return false;
    }
};

struct KeyCombo {
    uint32_t vk = 0;   // Win32 virtual key code
    uint32_t mods = 0; // MOD_ALT=1, MOD_CONTROL=2, MOD_SHIFT=4, MOD_WIN=8
    bool valid() const { return vk != 0; }
    bool operator==(const KeyCombo& o) const { return vk == o.vk && mods == o.mods; }
};

struct AppConfig {
    std::string selectedProfileId; // empty = Windows offline SAPI voice
    std::vector<VoiceProfile> profiles;
    double speed = 1.3;
    std::string hotkeyMode = "singleTap"; // "singleTap" | "combo"
    std::string hotkeyMod = "control";    // "control" | "alt" | "shift" | "win"
    std::string hotkeySide = "both";      // "both" | "left" | "right"
    KeyCombo hotkeyCombo{0x53, 1};        // Alt+S default custom combo
    bool hasCustomCombo = false;
    bool recentCopyFallback = true;
    KeyCombo clipboardCombo{0, 0};
    bool readBrackets = true;
    bool skipURLs = true;
    AppLang language = AppLang::System;
    bool didShowWelcome = false;

    const VoiceProfile* activeProfile() const {
        if (selectedProfileId.empty()) return nullptr;
        for (const auto& p : profiles) {
            if (p.id == selectedProfileId && p.isReady()) return &p;
        }
        return nullptr;
    }

    std::string toJson() const {
        std::ostringstream o;
        o << "{\n";
        o << "  \"selectedProfileId\": \"" << jsonEscape(selectedProfileId) << "\",\n";
        o << "  \"speed\": " << std::fixed << std::setprecision(2) << snapSpeed(speed) << ",\n";
        o << "  \"hotkeyMode\": \"" << jsonEscape(hotkeyMode) << "\",\n";
        o << "  \"hotkeyMod\": \"" << jsonEscape(hotkeyMod) << "\",\n";
        o << "  \"hotkeySide\": \"" << jsonEscape(hotkeySide) << "\",\n";
        o << "  \"hotkeyVk\": " << hotkeyCombo.vk << ",\n";
        o << "  \"hotkeyMods\": " << hotkeyCombo.mods << ",\n";
        o << "  \"hasCustomCombo\": " << (hasCustomCombo ? "true" : "false") << ",\n";
        o << "  \"recentCopyFallback\": " << (recentCopyFallback ? "true" : "false") << ",\n";
        o << "  \"clipVk\": " << clipboardCombo.vk << ",\n";
        o << "  \"clipMods\": " << clipboardCombo.mods << ",\n";
        o << "  \"readBrackets\": " << (readBrackets ? "true" : "false") << ",\n";
        o << "  \"skipURLs\": " << (skipURLs ? "true" : "false") << ",\n";
        o << "  \"language\": \"" << codeFromLang(language) << "\",\n";
        o << "  \"didShowWelcome\": " << (didShowWelcome ? "true" : "false") << ",\n";
        o << "  \"profiles\": [\n";
        for (size_t i = 0; i < profiles.size(); ++i) {
            const auto& p = profiles[i];
            o << "    {\"id\":\"" << jsonEscape(p.id)
              << "\",\"name\":\"" << jsonEscape(p.name)
              << "\",\"provider\":\"" << providerToStr(p.provider)
              << "\",\"url\":\"" << jsonEscape(p.url)
              << "\",\"apiKey\":\"" << jsonEscape(p.apiKey)
              << "\",\"model\":\"" << jsonEscape(p.model)
              << "\",\"voice\":\"" << jsonEscape(p.voice)
              << "\",\"command\":\"" << jsonEscape(p.command) << "\"}"
              << (i + 1 < profiles.size() ? "," : "") << "\n";
        }
        o << "  ]\n}\n";
        return o.str();
    }

    static AppConfig fromJson(const std::string& raw) {
        AppConfig c;
        std::string s; double n = 0; bool b = false;
        if (extractJsonString(raw, "selectedProfileId", s)) c.selectedProfileId = s;
        if (extractJsonNumber(raw, "speed", n)) c.speed = snapSpeed(n);
        if (extractJsonString(raw, "hotkeyMode", s)) c.hotkeyMode = s;
        if (extractJsonString(raw, "hotkeyMod", s)) c.hotkeyMod = s;
        if (extractJsonString(raw, "hotkeySide", s)) c.hotkeySide = s;
        if (extractJsonNumber(raw, "hotkeyVk", n)) c.hotkeyCombo.vk = uint32_t(n);
        if (extractJsonNumber(raw, "hotkeyMods", n)) c.hotkeyCombo.mods = uint32_t(n);
        if (extractJsonBool(raw, "hasCustomCombo", b)) c.hasCustomCombo = b;
        if (extractJsonBool(raw, "recentCopyFallback", b)) c.recentCopyFallback = b;
        if (extractJsonNumber(raw, "clipVk", n)) c.clipboardCombo.vk = uint32_t(n);
        if (extractJsonNumber(raw, "clipMods", n)) c.clipboardCombo.mods = uint32_t(n);
        if (extractJsonBool(raw, "readBrackets", b)) c.readBrackets = b;
        if (extractJsonBool(raw, "skipURLs", b)) c.skipURLs = b;
        if (extractJsonString(raw, "language", s)) c.language = langFromCode(s);
        if (extractJsonBool(raw, "didShowWelcome", b)) c.didShowWelcome = b;

        size_t arrPos = raw.find("\"profiles\"");
        if (arrPos != std::string::npos) {
            size_t openBr = raw.find('[', arrPos);
            if (openBr != std::string::npos) {
                size_t cur = openBr + 1;
                while (cur < raw.size()) {
                    size_t objStart = raw.find('{', cur);
                    size_t arrEnd = raw.find(']', cur);
                    if (objStart == std::string::npos || (arrEnd != std::string::npos && arrEnd < objStart)) break;
                    // Find matching '}' skipping string literals
                    size_t objEnd = objStart + 1;
                    bool inStr = false;
                    while (objEnd < raw.size()) {
                        char ch = raw[objEnd];
                        if (ch == '\\' && inStr) { objEnd += 2; continue; }
                        if (ch == '"') inStr = !inStr;
                        else if (ch == '}' && !inStr) break;
                        ++objEnd;
                    }
                    if (objEnd >= raw.size()) break;
                    std::string obj = raw.substr(objStart, objEnd - objStart + 1);
                    VoiceProfile vp;
                    std::string pv;
                    if (extractJsonString(obj, "id", vp.id)) {
                        extractJsonString(obj, "name", vp.name);
                        if (extractJsonString(obj, "provider", pv)) vp.provider = providerFromStr(pv);
                        extractJsonString(obj, "url", vp.url);
                        extractJsonString(obj, "apiKey", vp.apiKey);
                        extractJsonString(obj, "model", vp.model);
                        extractJsonString(obj, "voice", vp.voice);
                        extractJsonString(obj, "command", vp.command);
                        c.profiles.push_back(vp);
                    }
                    cur = objEnd + 1;
                }
            }
        }
        return c;
    }
};

// MARK: - Text Cleaner & Progressive Linguistic Chunker

struct TextCleaner {
    static std::string replaceAll(std::string s, const std::string& from, const std::string& to) {
        size_t pos = 0;
        while ((pos = s.find(from, pos)) != std::string::npos) {
            s.replace(pos, from.size(), to);
            pos += to.size();
        }
        return s;
    }

    static std::string normalize(const std::string& text, bool readBrackets, bool skipURLs) {
        std::string s = text;
        if (skipURLs) {
            static const std::regex urlRe(R"(https?://[^\s\)\]\xE3\x80\x82\xEF\xBC\x8C\xEF\xBC\x81\xEF\xBC\x9F]+)");
            s = std::regex_replace(s, urlRe, "");
        }
        static const std::regex boldRe(R"(\*\*(.+?)\*\*)");
        static const std::regex underRe(R"(__(.+?)__)");
        static const std::regex codeRe(R"(`([^`\n]+)`)");
        static const std::regex headRe(R"((^|\n)[ \t]{0,3}#{1,6}[ \t]+)");
        s = std::regex_replace(s, boldRe, "$1");
        s = std::regex_replace(s, underRe, "$1");
        s = std::regex_replace(s, codeRe, "$1");
        s = std::regex_replace(s, headRe, "$1");
        if (!readBrackets) return s;

        static const std::regex citeRe(R"(\[\s*\d{1,3}(?:\s*[-,]\s*\d{1,3})*\s*\])");
        s = std::regex_replace(s, citeRe, "");
        static const std::regex emptyRe(R"(\(\s*\)|\[\s*\])");
        s = std::regex_replace(s, emptyRe, "");
        s = replaceAll(s, "\xEF\xBC\x88\xEF\xBC\x89", ""); // （）
        s = replaceAll(s, "\xE3\x80\x90\xE3\x80\x91", ""); // 【】
        for (const char* br : {"(", ")", "[", "]", "\xEF\xBC\x88", "\xEF\xBC\x89", "\xE3\x80\x90", "\xE3\x80\x91"}) {
            s = replaceAll(s, br, ", ");
        }
        static const std::regex dupComma(R"(,\s*(,\s*)+)");
        s = std::regex_replace(s, dupComma, ", ");
        return trim(s);
    }

    static std::vector<std::string> progressiveChunks(const std::string& text) {
        std::string t = trim(text);
        if (t.empty()) return {};
        // UTF-8 safe sentence & progressive sprint-to-cruise chunker
        auto targetLen = [](size_t idx) -> size_t {
            if (idx == 0) return 96;
            if (idx == 1) return 220;
            return 420;
        };
        std::vector<std::string> out;
        std::string cur;
        size_t i = 0;
        while (i < text.size()) {
            unsigned char b = static_cast<unsigned char>(text[i]);
            size_t clen = 1;
            if ((b & 0xE0) == 0xC0) clen = 2;
            else if ((b & 0xF0) == 0xE0) clen = 3;
            else if ((b & 0xF8) == 0xF0) clen = 4;
            if (i + clen > text.size()) clen = text.size() - i;
            std::string ch = text.substr(i, clen);
            cur += ch;
            i += clen;

            bool isEnd = (ch == "." || ch == "!" || ch == "?" || ch == ";" || ch == "\n" ||
                          ch == "\xE3\x80\x82" || ch == "\xEF\xBC\x81" || ch == "\xEF\xBC\x9F" || ch == "\xEF\xBC\x9B");
            bool isClause = (ch == "," || ch == "\xEF\xBC\x8C" || ch == "\xE3\x80\x81" || ch == ":" || ch == "\xEF\xBC\x9A");
            size_t lim = targetLen(out.size());
            if ((isEnd && cur.size() >= lim / 2) || (isClause && cur.size() >= lim) || cur.size() >= lim + 160) {
                if (!trim(cur).empty()) out.push_back(cur);
                cur.clear();
            }
        }
        if (!trim(cur).empty()) out.push_back(cur);
        return out;
    }
};

// MARK: - Client-Side PCM DSP Filter (WAV/FLLR Strip, Silence Trim, 5ms Anti-Click Fades)

class ChunkDSPFilter {
public:
    explicit ChunkDSPFilter(bool isFirst) : firstChunk_(isFirst) {}

    std::vector<int16_t> process(const uint8_t* data, size_t len) {
        if (!len) return {};
        std::vector<uint8_t> buf;
        if (!headerDone_) {
            hdrBuf_.insert(hdrBuf_.end(), data, data + len);
            if (hdrBuf_.size() >= 4 && std::memcmp(hdrBuf_.data(), "RIFF", 4) == 0) {
                size_t p = 12;
                while (p + 8 <= hdrBuf_.size()) {
                    uint32_t sz = uint32_t(hdrBuf_[p + 4]) | (uint32_t(hdrBuf_[p + 5]) << 8) |
                                  (uint32_t(hdrBuf_[p + 6]) << 16) | (uint32_t(hdrBuf_[p + 7]) << 24);
                    if (std::memcmp(hdrBuf_.data() + p, "data", 4) == 0) {
                        headerDone_ = true;
                        buf.assign(hdrBuf_.begin() + p + 8, hdrBuf_.end());
                        hdrBuf_.clear();
                        break;
                    }
                    p += 8 + sz + (sz & 1);
                }
                if (!headerDone_) {
                    if (hdrBuf_.size() > 65536) {
                        headerDone_ = true;
                        buf = std::move(hdrBuf_);
                    } else {
                        return {};
                    }
                }
            } else if (hdrBuf_.size() >= 4) {
                headerDone_ = true;
                buf = std::move(hdrBuf_);
            } else {
                return {};
            }
        } else {
            buf.assign(data, data + len);
        }

        if (hasCarry_) {
            buf.insert(buf.begin(), carry_);
            hasCarry_ = false;
        }
        if (buf.size() & 1) {
            carry_ = buf.back();
            hasCarry_ = true;
            buf.pop_back();
        }
        std::vector<int16_t> out;
        out.reserve(buf.size() / 2);
        for (size_t i = 0; i < buf.size(); i += 2) {
            int16_t s = int16_t(uint16_t(buf[i]) | (uint16_t(buf[i + 1]) << 8));
            if (!startedSpeech_) {
                if (!firstChunk_ && std::abs(s) < 90) continue;
                startedSpeech_ = true;
            }
            if (fadeInIdx_ < 120) {
                double g = double(fadeInIdx_) / 120.0;
                s = int16_t(std::lround(double(s) * g));
                ++fadeInIdx_;
            }
            tailRing_.push_back(s);
            if (tailRing_.size() > 120) {
                out.push_back(tailRing_.front());
                tailRing_.erase(tailRing_.begin());
            }
        }
        return out;
    }

    std::vector<int16_t> finish(bool isLast, bool strongPause) {
        std::vector<int16_t> out;
        while (!tailRing_.empty() && std::abs(tailRing_.back()) < 80) tailRing_.pop_back();
        size_t n = tailRing_.size();
        for (size_t i = 0; i < n; ++i) {
            double g = (n > 1) ? (1.0 - double(i) / double(n - 1)) : 0.0;
            out.push_back(int16_t(std::lround(double(tailRing_[i]) * g)));
        }
        tailRing_.clear();
        if (!isLast && startedSpeech_) {
            size_t gap = strongPause ? 4800 : 1920;
            out.insert(out.end(), gap, 0);
        }
        return out;
    }

private:
    bool firstChunk_ = true;
    bool headerDone_ = false;
    bool startedSpeech_ = false;
    bool hasCarry_ = false;
    uint8_t carry_ = 0;
    int fadeInIdx_ = 0;
    std::vector<uint8_t> hdrBuf_;
    std::vector<int16_t> tailRing_;
};

// MARK: - WSOLA Pitch-Preserving Real-Time Speed Controller (24kHz mono, 1.00x .. 2.00x)

class WSOLAStretcher {
public:
    static constexpr int kWin = 480;   // 20ms @ 24kHz
    static constexpr int kHalf = 240;  // 10ms synthesis hop
    static constexpr int kSeek = 96;   // +-4ms similarity search

    WSOLAStretcher() {
        hann_.resize(kWin);
        for (int i = 0; i < kWin; ++i) {
            hann_[i] = 0.5f * (1.0f - std::cos(2.0f * 3.1415926535f * float(i) / float(kWin - 1)));
        }
        overlap_.assign(kHalf, 0.0f);
    }

    void reset() {
        inBuf_.clear();
        overlap_.assign(kHalf, 0.0f);
        hasOverlap_ = false;
        inCursor_ = 0.0;
    }

    std::vector<int16_t> process(const int16_t* samples, size_t count, double speed) {
        double rate = snapSpeed(speed);
        if (rate <= 1.005 && inBuf_.empty() && !hasOverlap_) {
            return std::vector<int16_t>(samples, samples + count);
        }
        inBuf_.insert(inBuf_.end(), samples, samples + count);
        std::vector<int16_t> out;
        while (static_cast<int>(inBuf_.size()) >= static_cast<int>(inCursor_) + kWin + kSeek) {
            int nominal = static_cast<int>(std::floor(inCursor_));
            int bestOff = 0;
            if (hasOverlap_) {
                int lo = std::max(0, nominal - kSeek);
                int hi = std::min(static_cast<int>(inBuf_.size()) - kWin, nominal + kSeek);
                double bestScore = -1e30;
                for (int cand = lo; cand <= hi; cand += 4) {
                    double dot = 0.0;
                    for (int k = 0; k < kHalf; k += 4) {
                        dot += double(overlap_[k]) * double(inBuf_[cand + k]);
                    }
                    if (dot > bestScore) { bestScore = dot; bestOff = cand - nominal; }
                }
            }
            int pos = nominal + bestOff;
            if (!hasOverlap_) {
                for (int i = 0; i < kHalf; ++i) out.push_back(inBuf_[pos + i]);
                for (int i = 0; i < kHalf; ++i) overlap_[i] = float(inBuf_[pos + kHalf + i]);
                hasOverlap_ = true;
            } else {
                for (int i = 0; i < kHalf; ++i) {
                    float wIn = hann_[i];
                    float wOut = 1.0f - wIn;
                    float v = overlap_[i] * wOut + float(inBuf_[pos + i]) * wIn;
                    v = std::max(-32768.0f, std::min(32767.0f, v));
                    out.push_back(int16_t(std::lround(v)));
                }
                for (int i = 0; i < kHalf; ++i) overlap_[i] = float(inBuf_[pos + kHalf + i]);
            }
            inCursor_ += double(kHalf) * rate;
            if (inCursor_ > 4096.0) {
                int drop = static_cast<int>(inCursor_) - kSeek - 64;
                if (drop > 0 && drop < static_cast<int>(inBuf_.size())) {
                    inBuf_.erase(inBuf_.begin(), inBuf_.begin() + drop);
                    inCursor_ -= double(drop);
                }
            }
        }
        return out;
    }

    std::vector<int16_t> flush() {
        std::vector<int16_t> out;
        if (hasOverlap_) {
            for (float v : overlap_) out.push_back(int16_t(std::lround(std::max(-32768.0f, std::min(32767.0f, v)))));
        }
        reset();
        return out;
    }

private:
    std::vector<float> hann_;
    std::vector<float> overlap_;
    std::vector<int16_t> inBuf_;
    bool hasOverlap_ = false;
    double inCursor_ = 0.0;
};

// MARK: - Provider Stream Line Parsers (Shared by Runtime & Unit Tests)

static inline bool parseVolcLine(const std::string& line, std::vector<uint8_t>& outPCM, std::string& outErr) {
    std::string s = trim(line);
    if (s.rfind("data:", 0) == 0) s = trim(s.substr(5));
    if (s.empty() || s == "[DONE]") return true;
    std::string ev;
    if (extractJsonString(s, "event", ev)) {
        if (ev == "audio") {
            std::string b64;
            if (extractJsonString(s, "audio", b64)) outPCM = decodeBase64(b64);
        } else if (ev == "error") {
            std::string msg;
            extractJsonString(s, "message", msg);
            outErr = msg.empty() ? "Volcengine error" : msg;
            return false;
        }
        return true;
    }
    double code = 0;
    if (extractJsonNumber(s, "code", code) && code != 0 && code != 20000000) {
        std::string msg;
        extractJsonString(s, "message", msg);
        outErr = msg.empty() ? ("Volcengine error " + std::to_string(int(code))) : msg;
        return false;
    }
    std::string b64;
    if (extractJsonString(s, "data", b64) && !b64.empty()) outPCM = decodeBase64(b64);
    return true;
}

static inline bool parseMiniMaxLine(const std::string& line, bool alreadyGot, std::vector<uint8_t>& outPCM, std::string& outErr) {
    std::string s = trim(line);
    if (s.empty() || s[0] == ':' || s.rfind("event:", 0) == 0) return true;
    if (s.rfind("data:", 0) == 0) s = trim(s.substr(5));
    if (s.empty() || s == "[DONE]") return true;
    double sc = 0;
    if (extractJsonNumber(s, "status_code", sc) && sc != 0) {
        std::string msg;
        extractJsonString(s, "status_msg", msg);
        outErr = "MiniMax error " + std::to_string(int(sc)) + ": " + msg;
        return false;
    }
    double st = 1;
    extractJsonNumber(s, "status", st);
    if (int(st) == 2 && alreadyGot) return true;
    std::string hex;
    if (extractJsonString(s, "audio", hex) && !hex.empty()) outPCM = decodeHex(hex);
    return true;
}

static inline bool parseGeminiLine(const std::string& line, std::vector<uint8_t>& outPCM, std::string& outErr) {
    std::string s = trim(line);
    if (s.empty() || s[0] == ':' || s.rfind("event:", 0) == 0) return true;
    if (s.rfind("data:", 0) == 0) s = trim(s.substr(5));
    if (s.empty() || s == "[DONE]") return true;
    if (s.find("\"error\"") != std::string::npos) {
        std::string msg;
        extractJsonString(s, "message", msg);
        outErr = msg.empty() ? "Gemini error" : msg;
        return false;
    }
    size_t dp = s.find("\"delta\"");
    if (dp != std::string::npos) {
        std::string b64;
        if (extractJsonString(s, "data", b64, dp) && !b64.empty()) outPCM = decodeBase64(b64);
    }
    return true;
}

// MARK: - Portable Core Self-Test Suite

static inline int runCoreSelfTests() {
    int fails = 0;
    auto check = [&](const char* name, bool ok) {
        std::printf("%s %s\n", ok ? "PASS" : "FAIL", name);
        if (!ok) ++fails;
    };

    check("speed snap & format",
          snapSpeed(1.074) == 1.07 && snapSpeed(0.2) == 1.0 && snapSpeed(5.0) == 2.0 && formatSpeed(1.65) == "1.65\xC3\x97");

    std::string n1 = TextCleaner::normalize("Check https://lianglive.com/voxtap/ **bold** [1, 2] end", true, true);
    check("TextCleaner URL/markdown/citation strip",
          n1.find("http") == std::string::npos && n1.find("bold") != std::string::npos && n1.find("[1") == std::string::npos);

    std::string big;
    for (int i = 0; i < 60; ++i) big += "Sentence number " + std::to_string(i) + " tests progressive chunking smoothly. ";
    auto ch = TextCleaner::progressiveChunks(big);
    std::string joined;
    for (const auto& c : ch) joined += c;
    check("progressiveChunks lossless & sprint-to-cruise",
          joined == big && ch.size() >= 6 && ch[0].size() < ch[2].size());

    // WAV 44B + fade DSP
    std::vector<uint8_t> wav(44 + 2000, 0);
    std::memcpy(wav.data(), "RIFF", 4);
    std::memcpy(wav.data() + 8, "WAVEfmt ", 8);
    wav[16] = 16;
    std::memcpy(wav.data() + 36, "data", 4);
    for (int i = 0; i < 1000; ++i) {
        int16_t s = 10000;
        wav[44 + i * 2] = uint8_t(s & 0xFF);
        wav[44 + i * 2 + 1] = uint8_t((s >> 8) & 0xFF);
    }
    ChunkDSPFilter dsp(false);
    auto p1 = dsp.process(wav.data(), wav.size());
    auto p2 = dsp.finish(true, false);
    p1.insert(p1.end(), p2.begin(), p2.end());
    check("ChunkDSPFilter strips WAV & applies fades", p1.size() == 1000 && p1.front() == 0 && p1[120] == 10000);

    // WSOLA 1.00x / 1.50x / 2.00x
    std::vector<int16_t> sine(24000);
    for (int i = 0; i < 24000; ++i) sine[i] = int16_t(12000.0 * std::sin(2.0 * 3.14159265 * 220.0 * i / 24000.0));
    WSOLAStretcher ws;
    auto fast = ws.process(sine.data(), sine.size(), 2.0);
    auto tail = ws.flush();
    fast.insert(fast.end(), tail.begin(), tail.end());
    check("WSOLA 2.00x halves duration cleanly", fast.size() > 10500 && fast.size() < 13500);

    // Provider stream parsers
    std::vector<uint8_t> pcm; std::string err;
    bool vOk = parseVolcLine(R"({"event":"audio","audio":"AQIDBA=="})", pcm, err) && pcm == std::vector<uint8_t>({1,2,3,4});
    pcm.clear();
    bool mOk = parseMiniMaxLine(R"(data: {"data":{"audio":"01020304","status":1},"base_resp":{"status_code":0}})", false, pcm, err) && pcm == std::vector<uint8_t>({1,2,3,4});
    pcm.clear();
    bool gOk = parseGeminiLine(R"(data: {"delta":{"data":"AQIDBA=="}})", pcm, err) && pcm == std::vector<uint8_t>({1,2,3,4});
    check("Volcengine / MiniMax / Gemini stream parsers", vOk && mOk && gOk);

    // Config JSON round-trip
    AppConfig cfg;
    cfg.speed = 1.72;
    cfg.language = AppLang::Ja;
    cfg.hasCustomCombo = true;
    cfg.hotkeyMode = "combo";
    cfg.hotkeyCombo = {0x53, 1};
    VoiceProfile vp;
    vp.id = "p1"; vp.name = "Grok Eve"; vp.provider = Provider::XAI; vp.apiKey = "test-key"; vp.voice = "eve";
    cfg.profiles.push_back(vp);
    cfg.selectedProfileId = "p1";
    AppConfig dec = AppConfig::fromJson(cfg.toJson());
    check("AppConfig JSON round-trip",
          dec.speed == 1.72 && dec.language == AppLang::Ja && dec.hasCustomCombo &&
          dec.profiles.size() == 1 && dec.profiles[0].voice == "eve" && dec.activeProfile() != nullptr);

    // 10-language locale resolution
    check("10-language locale resolution",
          resolveLocaleName("zh-CN") == AppLang::Zh &&
          resolveLocaleName("zh-TW") == AppLang::ZhHant &&
          resolveLocaleName("ja-JP") == AppLang::Ja &&
          resolveLocaleName("ko-KR") == AppLang::Ko &&
          resolveLocaleName("de-DE") == AppLang::De &&
          resolveLocaleName("ru-RU") == AppLang::Ru &&
          resolveLocaleName("sw-KE") == AppLang::En);

    return fails == 0 ? 0 : 1;
}

} // namespace voxtap

#ifdef VOXTAP_CORE_TEST
int main() { return voxtap::runCoreSelfTests(); }
#else

// ============================================================================
// MARK: - Native Windows Runtime (Win32 + WinHTTP + WaveOut + SAPI + Tray UI)
// ============================================================================

namespace voxtap {

static AppConfig g_cfg;
static std::mutex g_logMutex;
static std::wstring g_appDir;
static std::wstring g_cfgPath;
static std::wstring g_logPath;

static std::wstring utf8ToWide(const std::string& s) {
    if (s.empty()) return L"";
    int n = MultiByteToWideChar(CP_UTF8, 0, s.data(), int(s.size()), nullptr, 0);
    std::wstring w(n, 0);
    MultiByteToWideChar(CP_UTF8, 0, s.data(), int(s.size()), &w[0], n);
    return w;
}

static std::string wideToUtf8(const std::wstring& w) {
    if (w.empty()) return "";
    int n = WideCharToMultiByte(CP_UTF8, 0, w.data(), int(w.size()), nullptr, 0, nullptr, nullptr);
    std::string s(n, 0);
    WideCharToMultiByte(CP_UTF8, 0, w.data(), int(w.size()), &s[0], n, nullptr, nullptr);
    return s;
}

static AppLang resolvedLang() {
    if (g_cfg.language != AppLang::System) return g_cfg.language;
    wchar_t loc[LOCALE_NAME_MAX_LENGTH] = {};
    if (GetUserDefaultLocaleName(loc, LOCALE_NAME_MAX_LENGTH) > 0) {
        return resolveLocaleName(wideToUtf8(loc));
    }
    return AppLang::En;
}

static std::string L(const char* en, const char* zh) {
    AppLang r = resolvedLang();
    if (r == AppLang::En) return en;
    if (r == AppLang::Zh) return zh;
    const auto& tbl = langTable(r);
    auto it = tbl.find(en);
    return it != tbl.end() ? it->second : std::string(en);
}

static std::wstring LW(const char* en, const char* zh) {
    return utf8ToWide(L(en, zh));
}

static void initPaths() {
    wchar_t appData[MAX_PATH] = {};
    if (SUCCEEDED(SHGetFolderPathW(nullptr, CSIDL_APPDATA, nullptr, 0, appData))) {
        g_appDir = std::wstring(appData) + L"\\VoxTap";
        CreateDirectoryW(g_appDir.c_str(), nullptr);
        g_cfgPath = g_appDir + L"\\config.json";
        g_logPath = g_appDir + L"\\log.txt";
    }
}

static void writeLog(const std::string& msg) {
    std::lock_guard<std::mutex> lk(g_logMutex);
    if (g_logPath.empty()) return;
    SYSTEMTIME st; GetLocalTime(&st);
    char ts[64];
    std::snprintf(ts, sizeof(ts), "%04d-%02d-%02d %02d:%02d:%02d ",
                  st.wYear, st.wMonth, st.wDay, st.wHour, st.wMinute, st.wSecond);
    std::ofstream f(wideToUtf8(g_logPath), std::ios::app);
    if (f) f << ts << msg << "\n";
}

static void loadConfig() {
    std::ifstream f(wideToUtf8(g_cfgPath));
    if (!f) return;
    std::stringstream ss; ss << f.rdbuf();
    std::string raw = ss.str();
    if (!raw.empty()) g_cfg = AppConfig::fromJson(raw);
}

static void saveConfig() {
    if (g_cfgPath.empty()) return;
    std::wstring tmp = g_cfgPath + L".tmp";
    {
        std::ofstream f(wideToUtf8(tmp), std::ios::binary | std::ios::trunc);
        if (!f) return;
        std::string js = g_cfg.toJson();
        f.write(js.data(), js.size());
    }
    MoveFileExW(tmp.c_str(), g_cfgPath.c_str(), MOVEFILE_REPLACE_EXISTING);
}

// MARK: - Launch at Startup (HKCU Run Registry)

static bool isAutoStartEnabled() {
    HKEY hKey = nullptr;
    if (RegOpenKeyExW(HKEY_CURRENT_USER, L"Software\\Microsoft\\Windows\\CurrentVersion\\Run", 0, KEY_READ, &hKey) != ERROR_SUCCESS)
        return false;
    DWORD type = 0, cb = 0;
    bool ok = (RegQueryValueExW(hKey, L"VoxTap", nullptr, &type, nullptr, &cb) == ERROR_SUCCESS);
    RegCloseKey(hKey);
    return ok;
}

static void setAutoStart(bool enable) {
    HKEY hKey = nullptr;
    if (RegOpenKeyExW(HKEY_CURRENT_USER, L"Software\\Microsoft\\Windows\\CurrentVersion\\Run", 0, KEY_WRITE, &hKey) != ERROR_SUCCESS)
        return;
    if (enable) {
        wchar_t exe[MAX_PATH] = {};
        GetModuleFileNameW(nullptr, exe, MAX_PATH);
        std::wstring val = std::wstring(L"\"") + exe + L"\"";
        RegSetValueExW(hKey, L"VoxTap", 0, REG_SZ, reinterpret_cast<const BYTE*>(val.c_str()), DWORD((val.size() + 1) * sizeof(wchar_t)));
    } else {
        RegDeleteValueW(hKey, L"VoxTap");
    }
    RegCloseKey(hKey);
}

// MARK: - Minimal COM SAPI ISpVoice (Zero sapi.h dependency across MinGW/MSVC)

struct ISpVoiceMin : public IUnknown {
    virtual HRESULT STDMETHODCALLTYPE SetNotifySink(void*) = 0;
    virtual HRESULT STDMETHODCALLTYPE SetNotifyWindowMessage(HWND, UINT, WPARAM, LPARAM) = 0;
    virtual HRESULT STDMETHODCALLTYPE SetNotifyCallbackFunction(void*, WPARAM, LPARAM) = 0;
    virtual HRESULT STDMETHODCALLTYPE SetNotifyCallbackInterface(void*, WPARAM, LPARAM) = 0;
    virtual HRESULT STDMETHODCALLTYPE SetNotifyWin32Event() = 0;
    virtual HRESULT STDMETHODCALLTYPE WaitForNotifyEvent(DWORD) = 0;
    virtual HANDLE  STDMETHODCALLTYPE GetNotifyEventHandle() = 0;
    virtual HRESULT STDMETHODCALLTYPE SetInterest(ULONGLONG, ULONGLONG) = 0;
    virtual HRESULT STDMETHODCALLTYPE GetEvents(ULONG, void*, ULONG*) = 0;
    virtual HRESULT STDMETHODCALLTYPE GetInfo(void*) = 0;
    virtual HRESULT STDMETHODCALLTYPE SetOutput(IUnknown*, BOOL) = 0;
    virtual HRESULT STDMETHODCALLTYPE GetOutputObjectToken(void**) = 0;
    virtual HRESULT STDMETHODCALLTYPE GetOutputStream(void**) = 0;
    virtual HRESULT STDMETHODCALLTYPE Pause() = 0;
    virtual HRESULT STDMETHODCALLTYPE Resume() = 0;
    virtual HRESULT STDMETHODCALLTYPE SetVoice(void*) = 0;
    virtual HRESULT STDMETHODCALLTYPE GetVoice(void**) = 0;
    virtual HRESULT STDMETHODCALLTYPE Speak(LPCWSTR, DWORD, ULONG*) = 0;
    virtual HRESULT STDMETHODCALLTYPE SpeakStream(void*, DWORD, ULONG*) = 0;
    virtual HRESULT STDMETHODCALLTYPE GetStatus(void*, LPWSTR*) = 0;
    virtual HRESULT STDMETHODCALLTYPE Skip(LPCWSTR, long, ULONG*) = 0;
    virtual HRESULT STDMETHODCALLTYPE SetPriority(int) = 0;
    virtual HRESULT STDMETHODCALLTYPE GetPriority(int*) = 0;
    virtual HRESULT STDMETHODCALLTYPE SetAlertBoundary(int) = 0;
    virtual HRESULT STDMETHODCALLTYPE GetAlertBoundary(int*) = 0;
    virtual HRESULT STDMETHODCALLTYPE SetRate(long) = 0;
    virtual HRESULT STDMETHODCALLTYPE GetRate(long*) = 0;
    virtual HRESULT STDMETHODCALLTYPE SetVolume(USHORT) = 0;
    virtual HRESULT STDMETHODCALLTYPE GetVolume(USHORT*) = 0;
    virtual HRESULT STDMETHODCALLTYPE WaitUntilDone(ULONG) = 0;
};

static const CLSID kCLSID_SpVoice = {0x96749377, 0x3391, 0x11D2, {0x9E,0xE3,0x00,0xC0,0x4F,0x79,0x73,0x96}};
static const IID   kIID_ISpVoice  = {0x6C44DF74, 0x72B9, 0x4992, {0xA1,0xEC,0xEF,0x99,0x6E,0x04,0x22,0xD4}};

// MARK: - WaveOut Real-Time 24kHz Mono PCM Player

class WaveOutPlayer {
public:
    ~WaveOutPlayer() { stop(); }

    bool open() {
        std::lock_guard<std::mutex> lk(mu_);
        WAVEFORMATEX wf{};
        wf.wFormatTag = WAVE_FORMAT_PCM;
        wf.nChannels = 1;
        wf.nSamplesPerSec = 24000;
        wf.wBitsPerSample = 16;
        wf.nBlockAlign = 2;
        wf.nAvgBytesPerSec = 48000;
        stopped_ = false;
        if (waveOutOpen(&hwo_, WAVE_MAPPER, &wf, reinterpret_cast<DWORD_PTR>(&WaveOutPlayer::waveProc),
                        reinterpret_cast<DWORD_PTR>(this), CALLBACK_FUNCTION) != MMSYSERR_NOERROR) {
            hwo_ = nullptr;
            return false;
        }
        return true;
    }

    void feed(const std::vector<int16_t>& samples) {
        if (samples.empty() || stopped_) return;
        std::lock_guard<std::mutex> lk(mu_);
        if (!hwo_ || stopped_) return;
        auto* blk = new Block();
        blk->data = samples;
        blk->hdr.lpData = reinterpret_cast<LPSTR>(blk->data.data());
        blk->hdr.dwBufferLength = DWORD(blk->data.size() * sizeof(int16_t));
        blk->hdr.dwUser = reinterpret_cast<DWORD_PTR>(blk);
        if (waveOutPrepareHeader(hwo_, &blk->hdr, sizeof(WAVEHDR)) == MMSYSERR_NOERROR) {
            ++inFlight_;
            waveOutWrite(hwo_, &blk->hdr, sizeof(WAVEHDR));
        } else {
            delete blk;
        }
    }

    void waitDrain(const std::atomic<bool>& cancelFlag) {
        while (!cancelFlag.load() && inFlight_.load() > 0) {
            Sleep(20);
        }
    }

    void stop() {
        stopped_ = true;
        HWAVEOUT h = nullptr;
        {
            std::lock_guard<std::mutex> lk(mu_);
            h = hwo_;
            hwo_ = nullptr;
        }
        if (h) {
            waveOutReset(h);
            waveOutClose(h);
        }
        inFlight_ = 0;
    }

private:
    struct Block {
        WAVEHDR hdr{};
        std::vector<int16_t> data;
    };

    static void CALLBACK waveProc(HWAVEOUT hwo, UINT msg, DWORD_PTR inst, DWORD_PTR p1, DWORD_PTR) {
        if (msg == WOM_DONE) {
            auto* self = reinterpret_cast<WaveOutPlayer*>(inst);
            auto* hdr = reinterpret_cast<WAVEHDR*>(p1);
            if (hdr) {
                auto* blk = reinterpret_cast<Block*>(hdr->dwUser);
                waveOutUnprepareHeader(hwo, hdr, sizeof(WAVEHDR));
                delete blk;
            }
            if (self && self->inFlight_ > 0) --self->inFlight_;
        }
    }

    std::mutex mu_;
    HWAVEOUT hwo_ = nullptr;
    std::atomic<bool> stopped_{false};
    std::atomic<int> inFlight_{0};
};

// MARK: - WinHTTP Streaming Helper

static bool winHttpPostStream(
    const std::string& urlStr,
    const std::vector<std::pair<std::string, std::string>>& headers,
    const std::string& body,
    const std::atomic<bool>& cancel,
    const std::function<void(const uint8_t*, size_t)>& onData,
    int& outStatus,
    std::string& outErr)
{
    std::wstring wurl = utf8ToWide(urlStr);
    URL_COMPONENTS uc{};
    uc.dwStructSize = sizeof(uc);
    wchar_t host[256] = {}, path[2048] = {};
    uc.lpszHostName = host; uc.dwHostNameLength = 256;
    uc.lpszUrlPath = path; uc.dwUrlPathLength = 2048;
    if (!WinHttpCrackUrl(wurl.c_str(), DWORD(wurl.size()), 0, &uc)) {
        outErr = "Invalid URL";
        return false;
    }

    HINTERNET hSess = WinHttpOpen(L"VoxTap-Windows/1.1.0", WINHTTP_ACCESS_TYPE_AUTOMATIC_PROXY,
                                  WINHTTP_NO_PROXY_NAME, WINHTTP_NO_PROXY_BYPASS, 0);
    if (!hSess) { outErr = "WinHttpOpen failed"; return false; }
    WinHttpSetTimeouts(hSess, 10000, 15000, 30000, 35000);
    HINTERNET hConn = WinHttpConnect(hSess, host, uc.nPort, 0);
    if (!hConn) { WinHttpCloseHandle(hSess); outErr = "Connection failed"; return false; }

    DWORD flags = (uc.nScheme == INTERNET_SCHEME_HTTPS) ? WINHTTP_FLAG_SECURE : 0;
    HINTERNET hReq = WinHttpOpenRequest(hConn, L"POST", path, nullptr, WINHTTP_NO_REFERER,
                                        WINHTTP_DEFAULT_ACCEPT_TYPES, flags);
    if (!hReq) { WinHttpCloseHandle(hConn); WinHttpCloseHandle(hSess); outErr = "OpenRequest failed"; return false; }

    std::wstring hdrs;
    for (const auto& kv : headers) {
        hdrs += utf8ToWide(kv.first + ": " + kv.second + "\r\n");
    }
    BOOL sent = WinHttpSendRequest(hReq, hdrs.empty() ? WINHTTP_NO_ADDITIONAL_HEADERS : hdrs.c_str(),
                                   DWORD(hdrs.size()),
                                   const_cast<char*>(body.data()), DWORD(body.size()), DWORD(body.size()), 0);
    if (!sent || !WinHttpReceiveResponse(hReq, nullptr)) {
        outErr = "Network request failed";
        WinHttpCloseHandle(hReq); WinHttpCloseHandle(hConn); WinHttpCloseHandle(hSess);
        return false;
    }

    DWORD status = 0, sz = sizeof(status);
    WinHttpQueryHeaders(hReq, WINHTTP_QUERY_STATUS_CODE | WINHTTP_QUERY_FLAG_NUMBER,
                        WINHTTP_HEADER_NAME_BY_INDEX, &status, &sz, WINHTTP_NO_HEADER_INDEX);
    outStatus = int(status);

    std::string errBody;
    uint8_t buf[16384];
    DWORD avail = 0;
    while (!cancel.load() && WinHttpQueryDataAvailable(hReq, &avail) && avail > 0) {
        DWORD toRead = std::min<DWORD>(avail, sizeof(buf));
        DWORD got = 0;
        if (!WinHttpReadData(hReq, buf, toRead, &got) || got == 0) break;
        if (outStatus == 200) {
            onData(buf, got);
        } else if (errBody.size() < 400) {
            errBody.append(reinterpret_cast<const char*>(buf), got);
        }
    }
    WinHttpCloseHandle(hReq);
    WinHttpCloseHandle(hConn);
    WinHttpCloseHandle(hSess);

    if (cancel.load()) return false;
    if (outStatus != 200) {
        outErr = "HTTP " + std::to_string(outStatus) + (errBody.empty() ? "" : (": " + errBody.substr(0, 160)));
        return false;
    }
    return true;
}

// MARK: - Speech Session Manager

class SpeechManager {
public:
    std::function<void(bool speaking, const std::string& notice)> onStateChanged;

    bool isSpeaking() const { return speaking_.load(); }

    void setSpeed(double s) {
        liveSpeed_.store(snapSpeed(s));
        std::lock_guard<std::mutex> lk(sapiMu_);
        if (sapiVoice_) {
            long r = long(std::lround((snapSpeed(s) - 1.0) * 6.0));
            sapiVoice_->SetRate(std::min<long>(10, std::max<long>(-10, r)));
        }
    }

    void stop() {
        cancel_.store(true);
        {
            std::lock_guard<std::mutex> lk(sapiMu_);
            if (sapiVoice_) sapiVoice_->Speak(nullptr, 2 /*SPF_PURGEBEFORESPEAK*/, nullptr);
        }
        {
            std::lock_guard<std::mutex> lk(playerMu_);
            if (activePlayer_) activePlayer_->stop();
        }
        if (worker_.joinable()) worker_.join();
        speaking_.store(false);
        if (onStateChanged) onStateChanged(false, "");
    }

    void speak(const std::string& rawText, const VoiceProfile* profOpt) {
        stop();
        std::string cleaned = TextCleaner::normalize(rawText, g_cfg.readBrackets, g_cfg.skipURLs);
        std::string text = trim(cleaned).empty() ? trim(rawText) : cleaned;
        if (text.empty()) return;

        bool useCloud = (profOpt != nullptr && profOpt->isReady());
        VoiceProfile prof = useCloud ? *profOpt : VoiceProfile{};
        liveSpeed_.store(snapSpeed(g_cfg.speed));
        cancel_.store(false);
        speaking_.store(true);
        if (onStateChanged) onStateChanged(true, "");

        worker_ = std::thread([this, text, useCloud, prof]() {
            CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
            std::string errMsg;
            if (!useCloud) {
                runSapi(text, errMsg);
            } else {
                runStreamProfile(text, prof, errMsg);
            }
            CoUninitialize();
            speaking_.store(false);
            if (!cancel_.load() && onStateChanged) {
                onStateChanged(false, errMsg);
            }
        });
    }

private:
    void runSapi(const std::string& text, std::string& errMsg) {
        ISpVoiceMin* v = nullptr;
        HRESULT hr = CoCreateInstance(kCLSID_SpVoice, nullptr, CLSCTX_ALL, kIID_ISpVoice, reinterpret_cast<void**>(&v));
        if (FAILED(hr) || !v) { errMsg = "Windows SAPI unavailable"; return; }
        {
            std::lock_guard<std::mutex> lk(sapiMu_);
            sapiVoice_ = v;
        }
        long r = long(std::lround((liveSpeed_.load() - 1.0) * 6.0));
        v->SetRate(std::min<long>(10, std::max<long>(-10, r)));
        std::wstring wt = utf8ToWide(text);
        // SPF_ASYNC=1 | SPF_IS_NOT_XML=16
        v->Speak(wt.c_str(), 1 | 16, nullptr);
        while (!cancel_.load()) {
            if (v->WaitUntilDone(80) == S_OK) break;
        }
        if (cancel_.load()) v->Speak(nullptr, 2, nullptr);
        {
            std::lock_guard<std::mutex> lk(sapiMu_);
            sapiVoice_ = nullptr;
        }
        v->Release();
    }

    void runStreamProfile(const std::string& text, const VoiceProfile& prof, std::string& errMsg) {
        auto chunks = TextCleaner::progressiveChunks(text);
        if (chunks.empty()) return;

        auto player = std::make_shared<WaveOutPlayer>();
        if (!player->open()) { errMsg = "Audio output device unavailable"; return; }
        {
            std::lock_guard<std::mutex> lk(playerMu_);
            activePlayer_ = player;
        }

        WSOLAStretcher stretcher;
        bool gotAnyAudio = false;

        for (size_t idx = 0; idx < chunks.size() && !cancel_.load(); ++idx) {
            const std::string& piece = chunks[idx];
            bool isLast = (idx + 1 == chunks.size());
            ChunkDSPFilter dsp(idx == 0);
            bool chunkGot = false;
            std::string lineBuf;
            std::string streamErr;

            auto emitPCM = [&](const uint8_t* data, size_t len) {
                if (!len || cancel_.load()) return;
                chunkGot = true;
                gotAnyAudio = true;
                auto pcm = dsp.process(data, len);
                if (!pcm.empty()) {
                    auto stretched = stretcher.process(pcm.data(), pcm.size(), liveSpeed_.load());
                    if (!stretched.empty()) player->feed(stretched);
                }
            };

            auto feedLine = [&](const std::string& line) {
                std::vector<uint8_t> pcm;
                bool ok = true;
                if (prof.provider == Provider::Volcengine) ok = parseVolcLine(line, pcm, streamErr);
                else if (prof.provider == Provider::MiniMax) ok = parseMiniMaxLine(line, chunkGot, pcm, streamErr);
                else if (prof.provider == Provider::Gemini) ok = parseGeminiLine(line, pcm, streamErr);
                if (ok && !pcm.empty()) emitPCM(pcm.data(), pcm.size());
            };

            auto feedLineStream = [&](const uint8_t* data, size_t len) {
                lineBuf.append(reinterpret_cast<const char*>(data), len);
                size_t nl;
                while ((nl = lineBuf.find('\n')) != std::string::npos) {
                    std::string ln = lineBuf.substr(0, nl);
                    lineBuf.erase(0, nl + 1);
                    feedLine(ln);
                }
            };

            int httpStatus = 0;
            std::string reqErr;
            bool ok = false;

            if (prof.provider == Provider::OpenAI) {
                std::vector<std::pair<std::string, std::string>> h = {{"Content-Type", "application/json"}};
                if (!trim(prof.apiKey).empty()) h.push_back({"Authorization", "Bearer " + trim(prof.apiKey)});
                std::string body = "{\"model\":\"" + jsonEscape(prof.model) + "\",\"input\":\"" + jsonEscape(piece) +
                                   "\",\"voice\":\"" + jsonEscape(prof.voice) + "\",\"response_format\":\"pcm\",\"sample_rate\":24000}";
                ok = winHttpPostStream(trim(prof.url), h, body, cancel_, emitPCM, httpStatus, reqErr);
            } else if (prof.provider == Provider::XAI) {
                std::string lang = trim(prof.model).empty() ? "auto" : trim(prof.model);
                std::vector<std::pair<std::string, std::string>> h = {
                    {"Content-Type", "application/json"},
                    {"Authorization", "Bearer " + trim(prof.apiKey)}
                };
                std::string body = "{\"text\":\"" + jsonEscape(piece) + "\",\"voice_id\":\"" + jsonEscape(prof.voice) +
                                   "\",\"language\":\"" + jsonEscape(lang) +
                                   "\",\"output_format\":{\"codec\":\"pcm\",\"sample_rate\":24000}}";
                ok = winHttpPostStream("https://api.x.ai/v1/tts", h, body, cancel_, emitPCM, httpStatus, reqErr);
            } else if (prof.provider == Provider::Volcengine) {
                bool isV3 = (toLower(prof.model).find("2.0") == std::string::npos);
                if (isV3) {
                    std::string url = "https://voice.cn-beijing.volces.com/api/v3/text-to-speech/" + trim(prof.voice) + "/streaming";
                    std::vector<std::pair<std::string, std::string>> h = {
                        {"Content-Type", "application/json"},
                        {"X-Api-Key", trim(prof.apiKey)}
                    };
                    std::string body = "{\"text\":\"" + jsonEscape(piece) +
                                       "\",\"model_id\":\"doubao-seed-tts-3.0\",\"output_format\":{\"format\":\"pcm\",\"sample_rate\":24000}}";
                    ok = winHttpPostStream(url, h, body, cancel_, feedLineStream, httpStatus, reqErr);
                } else {
                    std::vector<std::pair<std::string, std::string>> h = {
                        {"Content-Type", "application/json"},
                        {"X-Api-Resource-Id", "seed-tts-2.0"},
                        {"X-Api-Key", trim(prof.apiKey)}
                    };
                    std::string body = "{\"user\":{\"uid\":\"voxtap\"},\"req_params\":{\"text\":\"" + jsonEscape(piece) +
                                       "\",\"speaker\":\"" + jsonEscape(prof.voice) +
                                       "\",\"audio_params\":{\"format\":\"pcm\",\"sample_rate\":24000}}}";
                    ok = winHttpPostStream("https://openspeech.bytedance.com/api/v3/tts/unidirectional", h, body, cancel_, feedLineStream, httpStatus, reqErr);
                }
                if (!lineBuf.empty()) feedLine(lineBuf);
            } else if (prof.provider == Provider::MiniMax) {
                std::string url = trim(prof.url).empty() ? "https://api.minimaxi.com/v1/t2a_v2" : trim(prof.url);
                std::vector<std::pair<std::string, std::string>> h = {
                    {"Content-Type", "application/json"},
                    {"Authorization", "Bearer " + trim(prof.apiKey)}
                };
                std::string body = "{\"model\":\"" + jsonEscape(prof.model) + "\",\"text\":\"" + jsonEscape(piece) +
                                   "\",\"stream\":true,\"stream_options\":{\"exclude_aggregated_audio\":true},"
                                   "\"voice_setting\":{\"voice_id\":\"" + jsonEscape(prof.voice) + "\",\"speed\":1.0,\"vol\":1.0,\"pitch\":0},"
                                   "\"audio_setting\":{\"sample_rate\":24000,\"format\":\"pcm\",\"channel\":1}}";
                ok = winHttpPostStream(url, h, body, cancel_, feedLineStream, httpStatus, reqErr);
                if (!lineBuf.empty()) feedLine(lineBuf);
            } else if (prof.provider == Provider::Gemini) {
                std::string url = "https://generativelanguage.googleapis.com/v1beta/interactions";
                std::vector<std::pair<std::string, std::string>> h = {
                    {"Content-Type", "application/json"},
                    {"x-goog-api-key", trim(prof.apiKey)}
                };
                std::string body = "{\"model\":\"" + jsonEscape(prof.model) +
                                   "\",\"input\":[{\"type\":\"user_input\",\"content\":[{\"type\":\"text\",\"text\":\"" + jsonEscape(piece) + "\"}]}],"
                                   "\"response_format\":{\"type\":\"audio\"},\"generation_config\":{\"speech_config\":[{\"voice\":\"" +
                                   jsonEscape(prof.voice) + "\"}]},\"stream\":true}";
                ok = winHttpPostStream(url, h, body, cancel_, feedLineStream, httpStatus, reqErr);
                if (!lineBuf.empty()) feedLine(lineBuf);
            } else if (prof.provider == Provider::CLI) {
                ok = runCliPipe(prof.command, piece, emitPCM, reqErr);
            }

            if (cancel_.load()) break;
            if (!ok || !streamErr.empty() || !chunkGot) {
                if (!gotAnyAudio) errMsg = !streamErr.empty() ? streamErr : (!reqErr.empty() ? reqErr : "No audio returned");
                break;
            }
            auto tail = dsp.finish(isLast, true);
            if (!tail.empty()) {
                auto st = stretcher.process(tail.data(), tail.size(), liveSpeed_.load());
                if (!st.empty()) player->feed(st);
            }
        }

        if (!cancel_.load()) {
            auto fl = stretcher.flush();
            if (!fl.empty()) player->feed(fl);
            player->waitDrain(cancel_);
        }
        player->stop();
        {
            std::lock_guard<std::mutex> lk(playerMu_);
            activePlayer_.reset();
        }
    }

    bool runCliPipe(const std::string& cmd, const std::string& text,
                    const std::function<void(const uint8_t*, size_t)>& onData, std::string& errOut) {
        SECURITY_ATTRIBUTES sa{sizeof(sa), nullptr, TRUE};
        HANDLE inR = nullptr, inW = nullptr, outR = nullptr, outW = nullptr;
        if (!CreatePipe(&inR, &inW, &sa, 0) || !CreatePipe(&outR, &outW, &sa, 0)) {
            errOut = "CreatePipe failed";
            return false;
        }
        SetHandleInformation(inW, HANDLE_FLAG_INHERIT, 0);
        SetHandleInformation(outR, HANDLE_FLAG_INHERIT, 0);

        STARTUPINFOW si{}; si.cb = sizeof(si);
        si.dwFlags = STARTF_USESTDHANDLES | STARTF_USESHOWWINDOW;
        si.wShowWindow = SW_HIDE;
        si.hStdInput = inR; si.hStdOutput = outW; si.hStdError = outW;
        PROCESS_INFORMATION pi{};
        std::wstring cmdline = L"cmd.exe /d /s /c \"" + utf8ToWide(cmd) + L"\"";
        BOOL ok = CreateProcessW(nullptr, &cmdline[0], nullptr, nullptr, TRUE, CREATE_NO_WINDOW, nullptr, nullptr, &si, &pi);
        CloseHandle(inR); CloseHandle(outW);
        if (!ok) {
            CloseHandle(inW); CloseHandle(outR);
            errOut = "Failed to launch command";
            return false;
        }
        DWORD written = 0;
        WriteFile(inW, text.data(), DWORD(text.size()), &written, nullptr);
        CloseHandle(inW);

        uint8_t buf[8192];
        DWORD got = 0;
        while (!cancel_.load() && ReadFile(outR, buf, sizeof(buf), &got, nullptr) && got > 0) {
            onData(buf, got);
        }
        if (cancel_.load()) TerminateProcess(pi.hProcess, 1);
        WaitForSingleObject(pi.hProcess, 1000);
        CloseHandle(outR);
        CloseHandle(pi.hProcess);
        CloseHandle(pi.hThread);
        return !cancel_.load();
    }

    std::atomic<bool> speaking_{false};
    std::atomic<bool> cancel_{false};
    std::atomic<double> liveSpeed_{1.3};
    std::thread worker_;
    std::mutex sapiMu_;
    ISpVoiceMin* sapiVoice_ = nullptr;
    std::mutex playerMu_;
    std::shared_ptr<WaveOutPlayer> activePlayer_;
};

// MARK: - Selection Capture & Clipboard Relay (with Explorer Desktop Guard)

static std::chrono::steady_clock::time_point g_lastUserCopyAt;
static DWORD g_internalClipSeq = 0;

static bool readClipboardText(std::string& out) {
    if (!OpenClipboard(nullptr)) return false;
    UINT fmtExcl = RegisterClipboardFormatW(L"ExcludeClipboardContentFromMonitorProcessing");
    bool ignored = (fmtExcl && IsClipboardFormatAvailable(fmtExcl));
    bool ok = false;
    if (!ignored) {
        HANDLE h = GetClipboardData(CF_UNICODETEXT);
        if (h) {
            const wchar_t* p = static_cast<const wchar_t*>(GlobalLock(h));
            if (p) { out = wideToUtf8(p); ok = true; GlobalUnlock(h); }
        }
    }
    CloseClipboard();
    return ok && !trim(out).empty();
}

static void writeClipboardText(const std::wstring& w) {
    if (!OpenClipboard(nullptr)) return;
    EmptyClipboard();
    if (!w.empty()) {
        size_t bytes = (w.size() + 1) * sizeof(wchar_t);
        HGLOBAL h = GlobalAlloc(GMEM_MOVEABLE, bytes);
        if (h) {
            void* p = GlobalLock(h);
            if (p) { std::memcpy(p, w.c_str(), bytes); GlobalUnlock(h); SetClipboardData(CF_UNICODETEXT, h); }
        }
    }
    g_internalClipSeq = GetClipboardSequenceNumber();
    CloseClipboard();
}

static std::string captureSelectedText() {
    HWND fg = GetForegroundWindow();
    if (fg) {
        wchar_t cls[128] = {};
        GetClassNameW(fg, cls, 128);
        // Never copy desktop or Explorer file icons unless renaming in an Edit box
        if (wcscmp(cls, L"Progman") == 0 || wcscmp(cls, L"WorkerW") == 0 || wcscmp(cls, L"CabinetWClass") == 0) {
            return "";
        }
    }
    std::wstring savedW;
    if (OpenClipboard(nullptr)) {
        HANDLE h = GetClipboardData(CF_UNICODETEXT);
        if (h) {
            const wchar_t* p = static_cast<const wchar_t*>(GlobalLock(h));
            if (p) { savedW = p; GlobalUnlock(h); }
        }
        CloseClipboard();
    }
    DWORD before = GetClipboardSequenceNumber();
    INPUT inp[6]{};
    int n = 0;
    // Release any lingering Shift/Alt/Win modifiers cleanly, then press Ctrl+C
    auto addKey = [&](WORD vk, DWORD fl) {
        inp[n].type = INPUT_KEYBOARD;
        inp[n].ki.wVk = vk;
        inp[n].ki.dwFlags = fl;
        ++n;
    };
    addKey(VK_CONTROL, 0);
    addKey('C', 0);
    addKey('C', KEYEVENTF_KEYUP);
    addKey(VK_CONTROL, KEYEVENTF_KEYUP);
    SendInput(n, inp, sizeof(INPUT));

    std::string result;
    for (int i = 0; i < 28; ++i) {
        Sleep(10);
        if (GetClipboardSequenceNumber() != before) {
            readClipboardText(result);
            writeClipboardText(savedW);
            break;
        }
    }
    return trim(result);
}

// MARK: - Studio Emerald Tray Flyout & Global Hotkeys

static constexpr UINT WM_TRAYICON     = WM_APP + 1;
static constexpr UINT WM_TRIGGER_MAIN = WM_APP + 2;
static constexpr UINT WM_TRIGGER_CLIP = WM_APP + 3;
static constexpr UINT WM_SPEECH_STATE = WM_APP + 4;
static constexpr UINT ID_TIMER_ANIM   = 101;
static constexpr int  HK_ID_MAIN      = 1;
static constexpr int  HK_ID_CLIP      = 2;

static HWND g_mainHwnd = nullptr;
static HWND g_flyoutHwnd = nullptr;
static HHOOK g_kbHook = nullptr;
static NOTIFYICONDATAW g_nid{};
static SpeechManager g_speech;
static std::string g_notice;

// Low-level single-modifier tap state
static std::atomic<bool> g_modDown{false};
static std::chrono::steady_clock::time_point g_modDownAt;

static bool matchesModifierVK(DWORD vk) {
    const std::string& m = g_cfg.hotkeyMod;
    const std::string& s = g_cfg.hotkeySide;
    if (m == "control") return (s == "left" && vk == VK_LCONTROL) || (s == "right" && vk == VK_RCONTROL) || (s == "both" && (vk == VK_LCONTROL || vk == VK_RCONTROL));
    if (m == "alt")     return (s == "left" && vk == VK_LMENU)    || (s == "right" && vk == VK_RMENU)    || (s == "both" && (vk == VK_LMENU || vk == VK_RMENU));
    if (m == "shift")   return (s == "left" && vk == VK_LSHIFT)   || (s == "right" && vk == VK_RSHIFT)   || (s == "both" && (vk == VK_LSHIFT || vk == VK_RSHIFT));
    if (m == "win")     return (s == "left" && vk == VK_LWIN)     || (s == "right" && vk == VK_RWIN)     || (s == "both" && (vk == VK_LWIN || vk == VK_RWIN));
    return false;
}

static LRESULT CALLBACK lowLevelKeyboardProc(int nCode, WPARAM wParam, LPARAM lParam) {
    if (nCode == HC_ACTION && g_cfg.hotkeyMode == "singleTap") {
        auto* kb = reinterpret_cast<KBDLLHOOKSTRUCT*>(lParam);
        if (!(kb->flags & LLKHF_INJECTED)) {
            bool down = (wParam == WM_KEYDOWN || wParam == WM_SYSKEYDOWN);
            bool up   = (wParam == WM_KEYUP || wParam == WM_SYSKEYUP);
            if (matchesModifierVK(kb->vkCode)) {
                if (down && !g_modDown.load()) {
                    g_modDown.store(true);
                    g_modDownAt = std::chrono::steady_clock::now();
                } else if (up && g_modDown.load()) {
                    g_modDown.store(false);
                    auto ms = std::chrono::duration_cast<std::chrono::milliseconds>(
                        std::chrono::steady_clock::now() - g_modDownAt).count();
                    if (ms < 500 && g_mainHwnd) PostMessageW(g_mainHwnd, WM_TRIGGER_MAIN, 0, 0);
                }
            } else if (down) {
                g_modDown.store(false);
            }
        }
    }
    return CallNextHookEx(g_kbHook, nCode, wParam, lParam);
}

static void syncHotkeys() {
    if (!g_mainHwnd) return;
    UnregisterHotKey(g_mainHwnd, HK_ID_MAIN);
    UnregisterHotKey(g_mainHwnd, HK_ID_CLIP);
    if (g_cfg.hotkeyMode == "combo" && g_cfg.hotkeyCombo.valid()) {
        RegisterHotKey(g_mainHwnd, HK_ID_MAIN, g_cfg.hotkeyCombo.mods | MOD_NOREPEAT, g_cfg.hotkeyCombo.vk);
    }
    if (g_cfg.clipboardCombo.valid()) {
        RegisterHotKey(g_mainHwnd, HK_ID_CLIP, g_cfg.clipboardCombo.mods | MOD_NOREPEAT, g_cfg.clipboardCombo.vk);
    }
}

static std::string hotkeyDisplay() {
    if (g_cfg.hotkeyMode == "combo" && g_cfg.hotkeyCombo.valid()) {
        std::string s;
        if (g_cfg.hotkeyCombo.mods & MOD_CONTROL) s += "Ctrl+";
        if (g_cfg.hotkeyCombo.mods & MOD_ALT)     s += "Alt+";
        if (g_cfg.hotkeyCombo.mods & MOD_SHIFT)   s += "Shift+";
        if (g_cfg.hotkeyCombo.mods & MOD_WIN)     s += "Win+";
        if (g_cfg.hotkeyCombo.vk >= VK_F1 && g_cfg.hotkeyCombo.vk <= VK_F20) {
            s += "F" + std::to_string(g_cfg.hotkeyCombo.vk - VK_F1 + 1);
        } else if ((g_cfg.hotkeyCombo.vk >= 'A' && g_cfg.hotkeyCombo.vk <= 'Z') ||
                   (g_cfg.hotkeyCombo.vk >= '0' && g_cfg.hotkeyCombo.vk <= '9')) {
            s.push_back(char(g_cfg.hotkeyCombo.vk));
        } else {
            s += "Key";
        }
        return s;
    }
    std::string m = g_cfg.hotkeyMod;
    if (!m.empty()) m[0] = char(std::toupper(static_cast<unsigned char>(m[0])));
    return m;
}

// MARK: - Minimalist Studio Emerald Flyout Window

enum class FlyoutRoute { Home, Hotkey, More };
static FlyoutRoute g_route = FlyoutRoute::Home;
static bool g_draggingSlider = false;
static double g_animPhase = 0.0;
static RECT g_sliderRect{};
static constexpr int kFlyW = 336;

struct ClickZone {
    RECT rc;
    std::function<void()> action;
};
static std::vector<ClickZone> g_zones;

static void triggerMainRead() {
    if (g_speech.isSpeaking()) {
        g_speech.stop();
        return;
    }
    std::string sel = captureSelectedText();
    if (!sel.empty()) {
        g_notice.clear();
        g_speech.speak(sel, g_cfg.activeProfile());
        return;
    }
    if (g_cfg.recentCopyFallback) {
        auto age = std::chrono::duration_cast<std::chrono::seconds>(
            std::chrono::steady_clock::now() - g_lastUserCopyAt).count();
        std::string clip;
        if (age <= 8 && readClipboardText(clip)) {
            g_notice.clear();
            g_speech.speak(clip, g_cfg.activeProfile());
            return;
        }
    }
    MessageBeep(MB_OK);
    g_notice = L("Select text first (or press Ctrl+C), then tap trigger key.", "请先选中文字（或 Ctrl+C 复制），再按触发键朗读");
    if (g_flyoutHwnd && IsWindowVisible(g_flyoutHwnd)) InvalidateRect(g_flyoutHwnd, nullptr, FALSE);
}

static void triggerClipboardRead() {
    if (g_speech.isSpeaking()) { g_speech.stop(); return; }
    std::string clip;
    if (readClipboardText(clip)) {
        g_notice.clear();
        g_speech.speak(clip, g_cfg.activeProfile());
    } else {
        MessageBeep(MB_OK);
    }
}

static void openProfileQuickDialog(HWND parent) {
    // Clean modal prompt via Windows Shell / config.json helper or quick provider selector
    HMENU m = CreatePopupMenu();
    AppendMenuW(m, MF_STRING, 1, L"OpenAI / Localhost (127.0.0.1)");
    AppendMenuW(m, MF_STRING, 2, L"Grok (xAI) TTS");
    AppendMenuW(m, MF_STRING, 3, L"Google Gemini 3.8 TTS");
    AppendMenuW(m, MF_STRING, 4, L"Volcengine Doubao 3.0 / 2.0");
    AppendMenuW(m, MF_STRING, 5, L"MiniMax / Hailuo Speech");
    AppendMenuW(m, MF_SEPARATOR, 0, nullptr);
    AppendMenuW(m, MF_STRING, 9, LW("Open config.json to edit API keys…", "打开 config.json 编辑 API 密钥…").c_str());
    POINT pt; GetCursorPos(&pt);
    int cmd = TrackPopupMenu(m, TPM_RETURNCMD | TPM_NONOTIFY, pt.x, pt.y, 0, parent, nullptr);
    DestroyMenu(m);
    if (cmd == 0) return;
    if (cmd >= 1 && cmd <= 5) {
        VoiceProfile vp;
        vp.id = "p-" + std::to_string(GetTickCount64());
        if (cmd == 1) { vp.provider = Provider::OpenAI; vp.name = "OpenAI / Local"; vp.url = "https://api.openai.com/v1/audio/speech"; vp.model = "gpt-4o-mini-tts"; vp.voice = "coral"; }
        if (cmd == 2) { vp.provider = Provider::XAI; vp.name = "Grok Voice"; vp.url = "https://api.x.ai/v1/tts"; vp.model = "auto"; vp.voice = "eve"; }
        if (cmd == 3) { vp.provider = Provider::Gemini; vp.name = "Gemini Voice"; vp.model = "gemini-3.8-flash-lite-tts"; vp.voice = "Kore"; }
        if (cmd == 4) { vp.provider = Provider::Volcengine; vp.name = "Doubao 3.0"; vp.model = "doubao-seed-tts-3.0"; vp.voice = "multi_female_xiaohe_taiwan_v3_uranus_bigtts"; }
        if (cmd == 5) { vp.provider = Provider::MiniMax; vp.name = "MiniMax Voice"; vp.url = "https://api.minimaxi.com/v1/t2a_v2"; vp.model = "speech-2.8-hd"; vp.voice = "female-tianmei"; }
        g_cfg.profiles.push_back(vp);
        saveConfig();
    }
    ShellExecuteW(nullptr, L"open", g_cfgPath.c_str(), nullptr, nullptr, SW_SHOWNORMAL);
}

static int computeFlyoutHeight() {
    if (g_route == FlyoutRoute::Home) {
        int h = 52 + (g_notice.empty() ? 0 : 44);
        h += 22 + int(2 + g_cfg.profiles.size()) * 34 + 12; // Voice card
        h += 54 + 24;                                      // Trigger key + tip
        h += 80;                                           // Speed slider card
        h += 76 + 14;                                      // Footer card
        return std::min(680, h);
    }
    if (g_route == FlyoutRoute::Hotkey) return 380;
    return 370;
}

static void positionAndShowFlyout(bool show) {
    if (!g_flyoutHwnd) return;
    if (!show) {
        ShowWindow(g_flyoutHwnd, SW_HIDE);
        KillTimer(g_flyoutHwnd, ID_TIMER_ANIM);
        return;
    }
    int h = computeFlyoutHeight();
    RECT wa{}; SystemParametersInfoW(SPI_GETWORKAREA, 0, &wa, 0);
    int x = wa.right - kFlyW - 12;
    int y = wa.bottom - h - 12;
    SetWindowPos(g_flyoutHwnd, HWND_TOPMOST, x, y, kFlyW, h, SWP_SHOWWINDOW);
    SetForegroundWindow(g_flyoutHwnd);
    if (g_cfg.speed >= 1.30) SetTimer(g_flyoutHwnd, ID_TIMER_ANIM, 25, nullptr);
    InvalidateRect(g_flyoutHwnd, nullptr, FALSE);
}

static void drawRoundedRect(HDC hdc, RECT rc, int r, COLORREF fill, COLORREF border) {
    HBRUSH br = CreateSolidBrush(fill);
    HPEN pen = CreatePen(PS_SOLID, 1, border);
    HGDIOBJ ob = SelectObject(hdc, br);
    HGDIOBJ op = SelectObject(hdc, pen);
    RoundRect(hdc, rc.left, rc.top, rc.right, rc.bottom, r * 2, r * 2);
    SelectObject(hdc, ob); SelectObject(hdc, op);
    DeleteObject(br); DeleteObject(pen);
}

static void drawTextUtf8(HDC hdc, const std::string& text, RECT rc, COLORREF col, UINT fmt, HFONT font) {
    std::wstring w = utf8ToWide(text);
    SetTextColor(hdc, col);
    SetBkMode(hdc, TRANSPARENT);
    HGDIOBJ of = SelectObject(hdc, font);
    DrawTextW(hdc, w.c_str(), int(w.size()), &rc, fmt | DT_SINGLELINE | DT_END_ELLIPSIS);
    SelectObject(hdc, of);
}

static void paintFlyout(HWND hwnd) {
    PAINTSTRUCT ps;
    HDC hdc = BeginPaint(hwnd, &ps);
    RECT cr; GetClientRect(hwnd, &cr);
    HDC mem = CreateCompatibleDC(hdc);
    HBITMAP bmp = CreateCompatibleBitmap(hdc, cr.right, cr.bottom);
    HGDIOBJ obmp = SelectObject(mem, bmp);

    // Studio Emerald Matte Obsidian Palette
    const COLORREF cBg      = RGB(11, 13, 12);
    const COLORREF cCard    = RGB(20, 24, 22);
    const COLORREF cBorder  = RGB(35, 43, 39);
    const COLORREF cText    = RGB(243, 245, 244);
    const COLORREF cMuted   = RGB(142, 152, 147);
    const COLORREF cAccent  = RGB(46, 184, 138);
    const COLORREF cOver    = RGB(255, 92, 97);

    HBRUSH bgBr = CreateSolidBrush(cBg);
    FillRect(mem, &cr, bgBr);
    DeleteObject(bgBr);

    HFONT fTitle = CreateFontW(-15, 0, 0, 0, FW_SEMIBOLD, 0, 0, 0, DEFAULT_CHARSET, 0, 0, CLEARTYPE_QUALITY, 0, L"Segoe UI");
    HFONT fBody  = CreateFontW(-13, 0, 0, 0, FW_NORMAL,   0, 0, 0, DEFAULT_CHARSET, 0, 0, CLEARTYPE_QUALITY, 0, L"Segoe UI");
    HFONT fBold  = CreateFontW(-13, 0, 0, 0, FW_SEMIBOLD, 0, 0, 0, DEFAULT_CHARSET, 0, 0, CLEARTYPE_QUALITY, 0, L"Segoe UI");
    HFONT fSmall = CreateFontW(-11, 0, 0, 0, FW_NORMAL,   0, 0, 0, DEFAULT_CHARSET, 0, 0, CLEARTYPE_QUALITY, 0, L"Segoe UI");

    g_zones.clear();
    const int pad = 14, cw = kFlyW - pad * 2;
    int y = 12;

    if (g_route == FlyoutRoute::Home) {
        drawTextUtf8(mem, "VoxTap", {pad, y, pad + 140, y + 26}, cText, DT_LEFT | DT_VCENTER, fTitle);
        RECT testRc = {kFlyW - pad - 60, y, kFlyW - pad, y + 26};
        drawRoundedRect(mem, testRc, 7, RGB(28, 34, 31), cBorder);
        drawTextUtf8(mem, g_speech.isSpeaking() ? L("Stop", "停止") : L("Test", "试听"), testRc, cText, DT_CENTER | DT_VCENTER, fSmall);
        g_zones.push_back({testRc, []() {
            if (g_speech.isSpeaking()) g_speech.stop();
            else g_speech.speak(L("VoxTap is ready to use. Enjoy instant read-aloud!", "VoxTap 测试成功，现在可以开始使用了。"), g_cfg.activeProfile());
        }});
        y += 38;

        if (!g_notice.empty()) {
            RECT nr = {pad, y, pad + cw, y + 36};
            drawRoundedRect(mem, nr, 10, RGB(34, 28, 22), RGB(90, 66, 36));
            drawTextUtf8(mem, g_notice, {nr.left + 10, nr.top, nr.right - 10, nr.bottom}, RGB(245, 200, 120), DT_LEFT | DT_VCENTER, fSmall);
            y += 44;
        }

        drawTextUtf8(mem, L("Voice Engines", "语音引擎"), {pad + 4, y, pad + cw, y + 18}, cMuted, DT_LEFT | DT_VCENTER, fSmall);
        y += 20;
        int rows = 2 + int(g_cfg.profiles.size());
        RECT vc = {pad, y, pad + cw, y + rows * 34 + 6};
        drawRoundedRect(mem, vc, 11, cCard, cBorder);
        int ry = y + 3;

        // Row 0: Windows System Voice
        bool sysSel = (g_cfg.activeProfile() == nullptr);
        RECT r0 = {pad + 4, ry, pad + cw - 4, ry + 34};
        drawTextUtf8(mem, (sysSel ? "\xE2\x97\x89  " : "\xE2\x97\x8B  ") + L("Windows System Voice (Offline)", "Windows 系统语音（免费离线）"),
                     {r0.left + 10, r0.top, r0.right - 10, r0.bottom}, sysSel ? cAccent : cText, DT_LEFT | DT_VCENTER, fBody);
        g_zones.push_back({r0, [hwnd]() { g_cfg.selectedProfileId.clear(); saveConfig(); InvalidateRect(hwnd, nullptr, FALSE); }});
        ry += 34;

        for (const auto& p : g_cfg.profiles) {
            bool sel = (g_cfg.activeProfile() && g_cfg.activeProfile()->id == p.id);
            RECT pr = {pad + 4, ry, pad + cw - 4, ry + 34};
            drawTextUtf8(mem, (sel ? "\xE2\x97\x89  " : "\xE2\x97\x8B  ") + p.name,
                         {pr.left + 10, pr.top, pr.right - 10, pr.bottom}, sel ? cAccent : (p.isReady() ? cText : cMuted), DT_LEFT | DT_VCENTER, fBody);
            std::string pid = p.id;
            g_zones.push_back({pr, [hwnd, pid]() { g_cfg.selectedProfileId = pid; saveConfig(); InvalidateRect(hwnd, nullptr, FALSE); }});
            ry += 34;
        }

        RECT addR = {pad + 4, ry, pad + cw - 4, ry + 34};
        drawTextUtf8(mem, "+  " + L("Add Voice Engine", "添加语音引擎"),
                     {addR.left + 10, addR.top, addR.right - 10, addR.bottom}, cAccent, DT_LEFT | DT_VCENTER, fBody);
        g_zones.push_back({addR, [hwnd]() { openProfileQuickDialog(hwnd); loadConfig(); positionAndShowFlyout(true); }});
        y = vc.bottom + 10;

        // Trigger Key card
        RECT hc = {pad, y, pad + cw, y + 42};
        drawRoundedRect(mem, hc, 11, cCard, cBorder);
        drawTextUtf8(mem, L("Trigger Key", "触发键"), {hc.left + 12, hc.top, hc.left + 110, hc.bottom}, cText, DT_LEFT | DT_VCENTER, fBold);
        drawTextUtf8(mem, hotkeyDisplay() + "  \xE2\x80\xBA", {hc.left + 110, hc.top, hc.right - 12, hc.bottom}, cMuted, DT_RIGHT | DT_VCENTER, fBody);
        g_zones.push_back({hc, []() { g_route = FlyoutRoute::Hotkey; positionAndShowFlyout(true); }});
        y = hc.bottom + 6;

        drawTextUtf8(mem, L("Select text, then tap trigger key to read.", "用法：选中文字后轻点触发键朗读（再按停止）"),
                     {pad + 4, y, pad + cw - 4, y + 16}, cMuted, DT_LEFT | DT_VCENTER, fSmall);
        y += 22;

        // Interactive Studio Emerald Speed Slider
        RECT sc = {pad, y, pad + cw, y + 70};
        drawRoundedRect(mem, sc, 11, cCard, cBorder);
        bool isMax = (g_cfg.speed >= 1.999);
        drawTextUtf8(mem, L("Reading Speed", "朗读语速"), {sc.left + 12, sc.top + 8, sc.left + 150, sc.top + 28}, cText, DT_LEFT | DT_VCENTER, fBold);
        drawTextUtf8(mem, formatSpeed(g_cfg.speed), {sc.right - 90, sc.top + 8, sc.right - 12, sc.top + 28}, isMax ? cOver : cAccent, DT_RIGHT | DT_VCENTER, fBold);

        g_sliderRect = {sc.left + 14, sc.top + 38, sc.right - 14, sc.top + 56};
        drawRoundedRect(mem, g_sliderRect, 9, RGB(30, 36, 33), cBorder);
        double frac = std::max(0.0, std::min(1.0, g_cfg.speed - 1.0));
        int fillW = std::max(18, int(std::lround(frac * (g_sliderRect.right - g_sliderRect.left))));
        RECT fillR = {g_sliderRect.left, g_sliderRect.top, g_sliderRect.left + fillW, g_sliderRect.bottom};
        drawRoundedRect(mem, fillR, 9, isMax ? cOver : cAccent, isMax ? cOver : cAccent);

        if (g_cfg.speed >= 1.30 && fillW > 36) {
            const char* glyphs[3] = {"\xE2\x99\xAA", "\xE2\x99\xAB", "\xE2\x99\xAC"};
            double spd = isMax ? 140.0 : (30.0 + (g_cfg.speed - 1.30) * 140.0);
            int span = std::max(24, fillW - 20);
            for (int i = 0; i < 5; ++i) {
                int gx = g_sliderRect.left + 6 + int(std::fmod(i * 41.0 + g_animPhase * spd, double(span)));
                int gy = g_sliderRect.top + 1 + int(std::sin(g_animPhase * 4.0 + i) * 2.0);
                drawTextUtf8(mem, glyphs[i % 3], {gx, gy, gx + 14, gy + 16}, RGB(255, 255, 255), DT_LEFT | DT_VCENTER, fSmall);
            }
        }
        int tx = g_sliderRect.left + int(std::lround(frac * (g_sliderRect.right - g_sliderRect.left - 18))) + 9;
        int ty = (g_sliderRect.top + g_sliderRect.bottom) / 2;
        drawRoundedRect(mem, {tx - 10, ty - 10, tx + 10, ty + 10}, 10, RGB(255, 255, 255), RGB(20, 20, 20));
        y = sc.bottom + 10;

        // Footer Card
        RECT fc = {pad, y, pad + cw, y + 72};
        drawRoundedRect(mem, fc, 11, cCard, cBorder);
        RECT moreR = {fc.left + 4, fc.top + 2, fc.right - 4, fc.top + 36};
        drawTextUtf8(mem, L("More Settings", "更多设置"), {moreR.left + 10, moreR.top, moreR.right - 24, moreR.bottom}, cText, DT_LEFT | DT_VCENTER, fBody);
        drawTextUtf8(mem, "\xE2\x80\xBA", {moreR.right - 24, moreR.top, moreR.right - 8, moreR.bottom}, cMuted, DT_RIGHT | DT_VCENTER, fBody);
        g_zones.push_back({moreR, []() { g_route = FlyoutRoute::More; positionAndShowFlyout(true); }});

        RECT quitR = {fc.left + 4, fc.top + 36, fc.right - 4, fc.top + 70};
        drawTextUtf8(mem, L("Quit VoxTap", "退出 VoxTap"), {quitR.left + 10, quitR.top, quitR.right - 10, quitR.bottom}, cText, DT_LEFT | DT_VCENTER, fBody);
        g_zones.push_back({quitR, []() { PostQuitMessage(0); }});
    } else if (g_route == FlyoutRoute::Hotkey) {
        RECT backR = {pad, y, pad + 72, y + 26};
        drawTextUtf8(mem, L("\xE2\x80\xB9 Back", "\xE2\x80\xB9 返回"), backR, cAccent, DT_LEFT | DT_VCENTER, fBody);
        drawTextUtf8(mem, L("Trigger Key", "触发键设置"), {pad + 72, y, kFlyW - pad - 72, y + 26}, cText, DT_CENTER | DT_VCENTER, fBold);
        g_zones.push_back({backR, []() { g_route = FlyoutRoute::Home; positionAndShowFlyout(true); }});
        y += 40;

        RECT mc = {pad, y, pad + cw, y + 4 * 36 + 8};
        drawRoundedRect(mem, mc, 11, cCard, cBorder);
        const char* mods[4] = {"control", "alt", "shift", "win"};
        const char* titles[4] = {"Control", "Alt", "Shift", "Win"};
        for (int i = 0; i < 4; ++i) {
            RECT r = {pad + 4, y + 4 + i * 36, pad + cw - 4, y + 4 + (i + 1) * 36};
            bool active = (g_cfg.hotkeyMode == "singleTap" && g_cfg.hotkeyMod == mods[i]);
            drawTextUtf8(mem, titles[i], {r.left + 12, r.top, r.right - 36, r.bottom}, cText, DT_LEFT | DT_VCENTER, fBody);
            if (active) drawTextUtf8(mem, "\xE2\x9C\x93", {r.right - 32, r.top, r.right - 10, r.bottom}, cAccent, DT_RIGHT | DT_VCENTER, fBold);
            std::string mk = mods[i];
            g_zones.push_back({r, [hwnd, mk]() {
                g_cfg.hotkeyMode = "singleTap"; g_cfg.hotkeyMod = mk; saveConfig(); syncHotkeys(); InvalidateRect(hwnd, nullptr, FALSE);
            }});
        }
        y = mc.bottom + 12;

        RECT sc = {pad, y, pad + cw, y + 3 * 34 + 8};
        drawRoundedRect(mem, sc, 11, cCard, cBorder);
        const char* sides[3] = {"both", "left", "right"};
        std::string stitles[3] = {L("Either Side", "左右均可"), L("Left Only", "仅左键"), L("Right Only", "仅右键")};
        for (int i = 0; i < 3; ++i) {
            RECT r = {pad + 4, y + 4 + i * 34, pad + cw - 4, y + 4 + (i + 1) * 34};
            bool active = (g_cfg.hotkeySide == sides[i]);
            drawTextUtf8(mem, stitles[i], {r.left + 12, r.top, r.right - 36, r.bottom}, cText, DT_LEFT | DT_VCENTER, fBody);
            if (active) drawTextUtf8(mem, "\xE2\x9C\x93", {r.right - 32, r.top, r.right - 10, r.bottom}, cAccent, DT_RIGHT | DT_VCENTER, fBold);
            std::string sk = sides[i];
            g_zones.push_back({r, [hwnd, sk]() { g_cfg.hotkeySide = sk; saveConfig(); InvalidateRect(hwnd, nullptr, FALSE); }});
        }
        y = sc.bottom + 12;

        RECT relayR = {pad, y, pad + cw, y + 38};
        drawRoundedRect(mem, relayR, 11, cCard, cBorder);
        drawTextUtf8(mem, L("Fresh copy relay (Ctrl+C -> tap in 8s)", "复制后 8 秒内按键直接朗读"),
                     {relayR.left + 12, relayR.top, relayR.right - 48, relayR.bottom}, cText, DT_LEFT | DT_VCENTER, fSmall);
        drawTextUtf8(mem, g_cfg.recentCopyFallback ? "ON" : "OFF",
                     {relayR.right - 44, relayR.top, relayR.right - 12, relayR.bottom}, g_cfg.recentCopyFallback ? cAccent : cMuted, DT_RIGHT | DT_VCENTER, fBold);
        g_zones.push_back({relayR, [hwnd]() { g_cfg.recentCopyFallback = !g_cfg.recentCopyFallback; saveConfig(); InvalidateRect(hwnd, nullptr, FALSE); }});
    } else {
        RECT backR = {pad, y, pad + 72, y + 26};
        drawTextUtf8(mem, L("\xE2\x80\xB9 Back", "\xE2\x80\xB9 返回"), backR, cAccent, DT_LEFT | DT_VCENTER, fBody);
        drawTextUtf8(mem, L("More Settings", "更多设置"), {pad + 72, y, kFlyW - pad - 72, y + 26}, cText, DT_CENTER | DT_VCENTER, fBold);
        g_zones.push_back({backR, []() { g_route = FlyoutRoute::Home; positionAndShowFlyout(true); }});
        y += 40;

        RECT card = {pad, y, pad + cw, y + 5 * 36 + 8};
        drawRoundedRect(mem, card, 11, cCard, cBorder);
        auto addToggle = [&](int idx, const std::string& label, bool on, std::function<void()> fn) {
            RECT r = {pad + 4, y + 4 + idx * 36, pad + cw - 4, y + 4 + (idx + 1) * 36};
            drawTextUtf8(mem, label, {r.left + 12, r.top, r.right - 56, r.bottom}, cText, DT_LEFT | DT_VCENTER, fBody);
            drawTextUtf8(mem, on ? "ON" : "OFF", {r.right - 50, r.top, r.right - 12, r.bottom}, on ? cAccent : cMuted, DT_RIGHT | DT_VCENTER, fBold);
            g_zones.push_back({r, fn});
        };
        addToggle(0, L("Read text in brackets (skip [1])", "朗读括号内文字（跳 [1]）"), g_cfg.readBrackets, [hwnd]() { g_cfg.readBrackets = !g_cfg.readBrackets; saveConfig(); InvalidateRect(hwnd, nullptr, FALSE); });
        addToggle(1, L("Skip URLs automatically", "自动跳过网址链接"), g_cfg.skipURLs, [hwnd]() { g_cfg.skipURLs = !g_cfg.skipURLs; saveConfig(); InvalidateRect(hwnd, nullptr, FALSE); });
        addToggle(2, L("Launch at Startup", "开机自动启动"), isAutoStartEnabled(), [hwnd]() { setAutoStart(!isAutoStartEnabled()); InvalidateRect(hwnd, nullptr, FALSE); });

        RECT langR = {pad + 4, y + 4 + 3 * 36, pad + cw - 4, y + 4 + 4 * 36};
        std::string curLangName = "Follow System";
        for (const auto& lm : allLanguages()) if (lm.lang == g_cfg.language) curLangName = (lm.lang == AppLang::System ? L("Follow System", "跟随系统") : lm.menuLabel);
        drawTextUtf8(mem, L("Language", "语言"), {langR.left + 12, langR.top, langR.left + 100, langR.bottom}, cText, DT_LEFT | DT_VCENTER, fBody);
        drawTextUtf8(mem, curLangName + "  \xE2\x96\xBE", {langR.left + 100, langR.top, langR.right - 12, langR.bottom}, cAccent, DT_RIGHT | DT_VCENTER, fBody);
        g_zones.push_back({langR, [hwnd]() {
            HMENU m = CreatePopupMenu();
            const auto& all = allLanguages();
            for (size_t i = 0; i < all.size(); ++i) {
                std::wstring t = (all[i].lang == AppLang::System) ? LW("Follow System", "跟随系统") : utf8ToWide(all[i].menuLabel);
                AppendMenuW(m, MF_STRING | (g_cfg.language == all[i].lang ? MF_CHECKED : 0), i + 1, t.c_str());
            }
            POINT pt; GetCursorPos(&pt);
            int pick = TrackPopupMenu(m, TPM_RETURNCMD | TPM_NONOTIFY, pt.x, pt.y, 0, hwnd, nullptr);
            DestroyMenu(m);
            if (pick > 0 && size_t(pick) <= all.size()) {
                g_cfg.language = all[pick - 1].lang;
                saveConfig();
                InvalidateRect(hwnd, nullptr, FALSE);
            }
        }});

        RECT logR = {pad + 4, y + 4 + 4 * 36, pad + cw - 4, y + 4 + 5 * 36};
        drawTextUtf8(mem, L("Open Config / Log Folder", "打开配置与日志目录"), {logR.left + 12, logR.top, logR.right - 12, logR.bottom}, cText, DT_LEFT | DT_VCENTER, fBody);
        g_zones.push_back({logR, []() { ShellExecuteW(nullptr, L"open", g_appDir.c_str(), nullptr, nullptr, SW_SHOWNORMAL); }});
        y = card.bottom + 12;

        RECT ab = {pad, y, pad + cw, y + 72};
        drawRoundedRect(mem, ab, 11, cCard, cBorder);
        drawTextUtf8(mem, std::string("VoxTap v") + kAppVersion, {ab.left + 12, ab.top + 4, ab.right - 12, ab.top + 36}, cText, DT_LEFT | DT_VCENTER, fBold);
        RECT webR = {ab.left + 12, ab.top + 38, ab.left + 130, ab.top + 64};
        RECT ghR  = {ab.left + 140, ab.top + 38, ab.left + 260, ab.top + 64};
        drawRoundedRect(mem, webR, 6, RGB(28, 34, 31), cBorder);
        drawRoundedRect(mem, ghR,  6, RGB(28, 34, 31), cBorder);
        drawTextUtf8(mem, L("Website\xE2\x86\x97", "官网\xE2\x86\x97"), webR, cAccent, DT_CENTER | DT_VCENTER, fSmall);
        drawTextUtf8(mem, "GitHub\xE2\x86\x97", ghR, cAccent, DT_CENTER | DT_VCENTER, fSmall);
        g_zones.push_back({webR, []() { ShellExecuteW(nullptr, L"open", L"https://lianglive.com/voxtap/", nullptr, nullptr, SW_SHOWNORMAL); }});
        g_zones.push_back({ghR,  []() { ShellExecuteW(nullptr, L"open", L"https://github.com/lianglive/voxtap", nullptr, nullptr, SW_SHOWNORMAL); }});
    }

    DeleteObject(fTitle); DeleteObject(fBody); DeleteObject(fBold); DeleteObject(fSmall);
    BitBlt(hdc, 0, 0, cr.right, cr.bottom, mem, 0, 0, SRCCOPY);
    SelectObject(mem, obmp);
    DeleteObject(bmp);
    DeleteDC(mem);
    EndPaint(hwnd, &ps);
}

static void updateSliderFromX(HWND hwnd, int x) {
    int w = std::max(1, int(g_sliderRect.right - g_sliderRect.left));
    double t = double(x - g_sliderRect.left) / double(w);
    double v = snapSpeed(1.0 + t);
    if (v != g_cfg.speed) {
        g_cfg.speed = v;
        g_speech.setSpeed(v);
        if (v >= 1.30) SetTimer(hwnd, ID_TIMER_ANIM, 25, nullptr);
        else KillTimer(hwnd, ID_TIMER_ANIM);
        InvalidateRect(hwnd, nullptr, FALSE);
    }
}

static LRESULT CALLBACK flyoutProc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp) {
    switch (msg) {
        case WM_PAINT:
            paintFlyout(hwnd);
            return 0;
        case WM_TIMER:
            if (wp == ID_TIMER_ANIM) {
                g_animPhase += 0.025;
                InvalidateRect(hwnd, nullptr, FALSE);
            }
            return 0;
        case WM_LBUTTONDOWN: {
            POINT pt{SHORT(LOWORD(lp)), SHORT(HIWORD(lp))};
            if (g_route == FlyoutRoute::Home && PtInRect(&g_sliderRect, pt)) {
                g_draggingSlider = true;
                SetCapture(hwnd);
                updateSliderFromX(hwnd, pt.x);
                return 0;
            }
            for (const auto& z : g_zones) {
                if (PtInRect(&z.rc, pt)) { z.action(); return 0; }
            }
            return 0;
        }
        case WM_MOUSEMOVE:
            if (g_draggingSlider) {
                updateSliderFromX(hwnd, SHORT(LOWORD(lp)));
            }
            return 0;
        case WM_LBUTTONUP:
            if (g_draggingSlider) {
                g_draggingSlider = false;
                ReleaseCapture();
                saveConfig();
            }
            return 0;
        case WM_ACTIVATE:
            if (LOWORD(wp) == WA_INACTIVE) {
                g_route = FlyoutRoute::Home;
                positionAndShowFlyout(false);
            }
            return 0;
        case WM_KEYDOWN:
            if (wp == VK_ESCAPE) {
                g_route = FlyoutRoute::Home;
                positionAndShowFlyout(false);
            }
            return 0;
    }
    return DefWindowProcW(hwnd, msg, wp, lp);
}

static LRESULT CALLBACK mainProc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp) {
    switch (msg) {
        case WM_TRAYICON:
            if (lp == WM_LBUTTONUP) {
                if (IsWindowVisible(g_flyoutHwnd)) positionAndShowFlyout(false);
                else { g_route = FlyoutRoute::Home; positionAndShowFlyout(true); }
            } else if (lp == WM_RBUTTONUP) {
                HMENU m = CreatePopupMenu();
                AppendMenuW(m, MF_STRING, 1, LW("Open VoxTap", "打开 VoxTap").c_str());
                AppendMenuW(m, MF_STRING, 2, LW("Quit VoxTap", "退出 VoxTap").c_str());
                POINT pt; GetCursorPos(&pt);
                SetForegroundWindow(hwnd);
                int c = TrackPopupMenu(m, TPM_RETURNCMD | TPM_NONOTIFY, pt.x, pt.y, 0, hwnd, nullptr);
                DestroyMenu(m);
                if (c == 1) { g_route = FlyoutRoute::Home; positionAndShowFlyout(true); }
                else if (c == 2) PostQuitMessage(0);
            }
            return 0;
        case WM_HOTKEY:
            if (wp == HK_ID_MAIN) triggerMainRead();
            else if (wp == HK_ID_CLIP) triggerClipboardRead();
            return 0;
        case WM_TRIGGER_MAIN:
            triggerMainRead();
            return 0;
        case WM_TRIGGER_CLIP:
            triggerClipboardRead();
            return 0;
        case WM_CLIPBOARDUPDATE:
            if (GetClipboardSequenceNumber() != g_internalClipSeq) {
                g_lastUserCopyAt = std::chrono::steady_clock::now();
            }
            return 0;
        case WM_SPEECH_STATE:
            if (g_flyoutHwnd && IsWindowVisible(g_flyoutHwnd)) InvalidateRect(g_flyoutHwnd, nullptr, FALSE);
            return 0;
        case WM_DESTROY:
            PostQuitMessage(0);
            return 0;
    }
    return DefWindowProcW(hwnd, msg, wp, lp);
}

} // namespace voxtap

int WINAPI wWinMain(HINSTANCE hInst, HINSTANCE, LPWSTR lpCmdLine, int) {
    if (lpCmdLine && (wcsstr(lpCmdLine, L"--selftest") || wcsstr(lpCmdLine, L"--smoketest"))) {
        if (AttachConsole(ATTACH_PARENT_PROCESS)) {
            FILE* fp = nullptr;
            freopen_s(&fp, "CONOUT$", "w", stdout);
        }
        return voxtap::runCoreSelfTests();
    }

    HANDLE hMutex = CreateMutexW(nullptr, TRUE, L"Local\\VoxTapSingleInstance");
    if (!hMutex || GetLastError() == ERROR_ALREADY_EXISTS) return 0;

    if (HMODULE u32 = GetModuleHandleW(L"user32.dll")) {
        using FnDpi = BOOL(WINAPI*)(HANDLE);
        if (auto fn = reinterpret_cast<FnDpi>(GetProcAddress(u32, "SetProcessDpiAwarenessContext"))) {
            fn(reinterpret_cast<HANDLE>(-4)); // DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2
        }
    }
    CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

    voxtap::initPaths();
    voxtap::loadConfig();
    voxtap::writeLog("VoxTap Windows v1.1.0 started");

    WNDCLASSEXW wc{sizeof(wc)};
    wc.lpfnWndProc = voxtap::mainProc;
    wc.hInstance = hInst;
    wc.lpszClassName = L"VoxTapTrayHost";
    RegisterClassExW(&wc);

    WNDCLASSEXW fc{sizeof(fc)};
    fc.lpfnWndProc = voxtap::flyoutProc;
    fc.hInstance = hInst;
    fc.hCursor = LoadCursorW(nullptr, IDC_ARROW);
    fc.lpszClassName = L"VoxTapFlyout";
    RegisterClassExW(&fc);

    voxtap::g_mainHwnd = CreateWindowExW(0, L"VoxTapTrayHost", L"VoxTap", 0, 0, 0, 0, 0, HWND_MESSAGE, nullptr, hInst, nullptr);
    AddClipboardFormatListener(voxtap::g_mainHwnd);

    voxtap::g_flyoutHwnd = CreateWindowExW(
        WS_EX_TOOLWINDOW | WS_EX_TOPMOST, L"VoxTapFlyout", L"VoxTap", WS_POPUP,
        0, 0, voxtap::kFlyW, 440, nullptr, nullptr, hInst, nullptr);
    // Windows 11 rounded corners + dark mode
    DWORD roundPref = 2; // DWMWCP_ROUND
    DwmSetWindowAttribute(voxtap::g_flyoutHwnd, 33 /*DWMWA_WINDOW_CORNER_PREFERENCE*/, &roundPref, sizeof(roundPref));
    BOOL dark = TRUE;
    DwmSetWindowAttribute(voxtap::g_flyoutHwnd, 20 /*DWMWA_USE_IMMERSIVE_DARK_MODE*/, &dark, sizeof(dark));

    voxtap::g_nid.cbSize = sizeof(voxtap::g_nid);
    voxtap::g_nid.hWnd = voxtap::g_mainHwnd;
    voxtap::g_nid.uID = 1;
    voxtap::g_nid.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP;
    voxtap::g_nid.uCallbackMessage = voxtap::WM_TRAYICON;
    voxtap::g_nid.hIcon = LoadIconW(hInst, MAKEINTRESOURCEW(1));
    wcscpy_s(voxtap::g_nid.szTip, L"VoxTap");
    Shell_NotifyIconW(NIM_ADD, &voxtap::g_nid);

    voxtap::g_speech.onStateChanged = [](bool, const std::string& err) {
        if (!err.empty()) {
            voxtap::g_notice = err;
            voxtap::writeLog("speech error: " + err);
            MessageBeep(MB_ICONHAND);
        }
        if (voxtap::g_mainHwnd) PostMessageW(voxtap::g_mainHwnd, voxtap::WM_SPEECH_STATE, 0, 0);
    };

    voxtap::g_kbHook = SetWindowsHookExW(WH_KEYBOARD_LL, voxtap::lowLevelKeyboardProc, hInst, 0);
    voxtap::syncHotkeys();

    if (!voxtap::g_cfg.didShowWelcome) {
        voxtap::g_cfg.didShowWelcome = true;
        voxtap::saveConfig();
        voxtap::positionAndShowFlyout(true);
    }

    MSG msg;
    while (GetMessageW(&msg, nullptr, 0, 0) > 0) {
        TranslateMessage(&msg);
        DispatchMessageW(&msg);
    }

    voxtap::g_speech.stop();
    if (voxtap::g_kbHook) UnhookWindowsHookEx(voxtap::g_kbHook);
    UnregisterHotKey(voxtap::g_mainHwnd, voxtap::HK_ID_MAIN);
    UnregisterHotKey(voxtap::g_mainHwnd, voxtap::HK_ID_CLIP);
    RemoveClipboardFormatListener(voxtap::g_mainHwnd);
    Shell_NotifyIconW(NIM_DELETE, &voxtap::g_nid);
    CoUninitialize();
    CloseHandle(hMutex);
    return 0;
}

#if !defined(_MSC_VER)
int WINAPI WinMain(HINSTANCE hInst, HINSTANCE hPrev, LPSTR, int nShow) {
    return wWinMain(hInst, hPrev, GetCommandLineW(), nShow);
}
#endif
#endif
