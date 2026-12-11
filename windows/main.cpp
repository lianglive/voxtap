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
#include <unordered_set>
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

static constexpr const char* kAppVersion = "1.2.0";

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
    std::string appId;
    std::string model = "gpt-4o-mini-tts";
    std::string voice = "coral";
    std::string command;

    std::string effectiveCLIVoice() const {
        if (provider != Provider::CLI) return "";
        std::string v = trim(voice);
        return (v == "coral") ? "" : v;
    }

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

    std::string nextDefaultName(Provider p, bool volcV2, bool isZh) const {
        std::string base;
        switch (p) {
            case Provider::OpenAI:     base = isZh ? "OpenAI \xE8\xAF\xAD\xE9\x9F\xB3" : "OpenAI Voice"; break;
            case Provider::XAI:        base = isZh ? "Grok \xE8\xAF\xAD\xE9\x9F\xB3" : "Grok Voice"; break;
            case Provider::Volcengine: base = volcV2 ? (isZh ? "\xE8\xB1\x86\xE5\x8C\x85 2.0" : "Doubao 2.0")
                                                     : (isZh ? "\xE8\xB1\x86\xE5\x8C\x85 3.0" : "Doubao 3.0"); break;
            case Provider::MiniMax:    base = isZh ? "\xE6\xB5\xB7\xE8\x9E\xBA\xE8\xAF\xAD\xE9\x9F\xB3" : "MiniMax Voice"; break;
            case Provider::Gemini:     base = isZh ? "Gemini \xE8\xAF\xAD\xE9\x9F\xB3" : "Gemini Voice"; break;
            case Provider::CLI:        base = isZh ? "\xE8\x87\xAA\xE5\xAE\x9A\xE4\xB9\x89" : "Custom"; break;
        }
        auto used = [&](const std::string& n) {
            for (const auto& vp : profiles) if (vp.name == n) return true;
            return false;
        };
        if (p == Provider::CLI) {
            for (int i = 1; i < 100; ++i) {
                std::string cand = base + " " + std::to_string(i);
                if (!used(cand)) return cand;
            }
        }
        if (!used(base)) return base;
        for (int i = 2; i < 100; ++i) {
            std::string cand = base + " " + std::to_string(i);
            if (!used(cand)) return cand;
        }
        return base;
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
              << "\",\"appId\":\"" << jsonEscape(p.appId)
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
                        extractJsonString(obj, "appId", vp.appId);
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

// MARK: - Semantic Version Comparison & CLI / OpenAI Voice Auto-Probe Parsers

static inline bool isVersionNewer(const std::string& remote, const std::string& current) {
    auto parseParts = [](const std::string& s) {
        std::vector<int> out;
        std::string t = trim(s);
        if (!t.empty() && (t[0] == 'v' || t[0] == 'V')) t.erase(0, 1);
        size_t i = 0;
        while (i < t.size()) {
            size_t j = t.find('.', i);
            std::string seg = (j == std::string::npos) ? t.substr(i) : t.substr(i, j - i);
            int val = 0;
            for (char ch : seg) {
                if (ch >= '0' && ch <= '9') val = val * 10 + (ch - '0');
                else break;
            }
            out.push_back(val);
            if (j == std::string::npos) break;
            i = j + 1;
        }
        while (out.size() < 3) out.push_back(0);
        return out;
    };
    auto r = parseParts(remote), c = parseParts(current);
    size_t n = std::max(r.size(), c.size());
    for (size_t i = 0; i < n; ++i) {
        int rv = (i < r.size()) ? r[i] : 0;
        int cv = (i < c.size()) ? c[i] : 0;
        if (rv != cv) return rv > cv;
    }
    return false;
}

struct DiscoveredVoice {
    std::string id;
    std::string name;
    std::string gender;
    std::string category;
    std::string tag;
};

struct CliVoiceCatalog {
    std::string defaultVoice;
    std::vector<std::string> featured;
    std::vector<DiscoveredVoice> voices;
};

static inline std::string extractDirectCliExecutable(const std::string& rawCmd) {
    std::string s = trim(rawCmd);
    if (s.empty()) return "";
    const char* bad = "|&;><`$%\n\r";
    if (s.find_first_of(bad) != std::string::npos) return "";
    std::string exe;
    size_t pos = 0;
    if (s[0] == '"') {
        size_t endq = s.find('"', 1);
        if (endq == std::string::npos || endq == 1) return "";
        exe = s.substr(1, endq - 1);
        pos = endq + 1;
    } else {
        while (pos < s.size() && !std::isspace(static_cast<unsigned char>(s[pos]))) ++pos;
        exe = s.substr(0, pos);
    }
    while (pos < s.size() && std::isspace(static_cast<unsigned char>(s[pos]))) ++pos;
    if (pos < s.size() && s[pos] != '-') return "";
    return trim(exe);
}

static inline size_t findMatchingBracket(const std::string& s, size_t openPos, char openCh, char closeCh) {
    if (openPos >= s.size() || s[openPos] != openCh) return std::string::npos;
    int depth = 0;
    bool inStr = false;
    for (size_t i = openPos; i < s.size(); ++i) {
        char c = s[i];
        if (c == '\\' && inStr) { ++i; continue; }
        if (c == '"') inStr = !inStr;
        else if (!inStr) {
            if (c == openCh) ++depth;
            else if (c == closeCh && --depth == 0) return i;
        }
    }
    return std::string::npos;
}

static inline bool readJsonStringAt(const std::string& s, size_t& pos, std::string& out) {
    if (pos >= s.size() || s[pos] != '"') return false;
    ++pos;
    std::string res;
    while (pos < s.size()) {
        char c = s[pos++];
        if (c == '"') { out = res; return true; }
        if (c == '\\' && pos < s.size()) {
            char e = s[pos++];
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
                    if (pos + 4 <= s.size()) {
                        uint32_t cp = std::strtoul(s.substr(pos, 4).c_str(), nullptr, 16);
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

static inline std::vector<std::string> parseJsonStringArray(const std::string& s, size_t openBr, size_t closeBr) {
    std::vector<std::string> out;
    size_t i = openBr + 1;
    while (i < closeBr) {
        while (i < closeBr && (std::isspace(static_cast<unsigned char>(s[i])) || s[i] == ',')) ++i;
        if (i < closeBr && s[i] == '"') {
            std::string val;
            if (readJsonStringAt(s, i, val)) out.push_back(val);
            else break;
        } else {
            ++i;
        }
    }
    return out;
}

static inline CliVoiceCatalog parseCliVoicesJson(const std::string& raw) {
    CliVoiceCatalog cat;
    std::string s = trim(raw);
    if (s.empty()) return cat;

    size_t arrOpen = std::string::npos;
    size_t arrClose = std::string::npos;
    if (s[0] == '[') {
        arrOpen = 0;
        arrClose = findMatchingBracket(s, 0, '[', ']');
    } else if (s[0] == '{') {
        extractJsonString(s, "default_voice", cat.defaultVoice);
        size_t fp = s.find("\"featured\"");
        if (fp != std::string::npos) {
            size_t fo = s.find('[', fp);
            size_t fc = (fo != std::string::npos) ? findMatchingBracket(s, fo, '[', ']') : std::string::npos;
            if (fo != std::string::npos && fc != std::string::npos) {
                cat.featured = parseJsonStringArray(s, fo, fc);
            }
        }
        size_t vp = s.find("\"voices\"");
        if (vp == std::string::npos) vp = s.find("\"data\"");
        if (vp != std::string::npos) {
            arrOpen = s.find('[', vp);
            if (arrOpen != std::string::npos) arrClose = findMatchingBracket(s, arrOpen, '[', ']');
        }
    }
    if (arrOpen == std::string::npos || arrClose == std::string::npos) return cat;

    std::unordered_set<std::string> seen;
    size_t i = arrOpen + 1;
    while (i < arrClose) {
        while (i < arrClose && (std::isspace(static_cast<unsigned char>(s[i])) || s[i] == ',')) ++i;
        if (i >= arrClose) break;
        if (s[i] == '"') {
            std::string id;
            if (!readJsonStringAt(s, i, id)) break;
            id = trim(id);
            if (!id.empty() && seen.insert(id).second) {
                std::string g;
                std::string lo = toLower(id);
                if (lo.rfind("zf_", 0) == 0 || lo.rfind("af_", 0) == 0 || lo.find("female") != std::string::npos) g = "\xE5\xA5\xB3";
                else if (lo.rfind("zm_", 0) == 0 || lo.rfind("am_", 0) == 0 || lo.find("male") != std::string::npos) g = "\xE7\x94\xB7";
                cat.voices.push_back({id, id, g, "", ""});
            }
        } else if (s[i] == '{') {
            size_t endObj = findMatchingBracket(s, i, '{', '}');
            if (endObj == std::string::npos || endObj > arrClose) break;
            std::string obj = s.substr(i, endObj - i + 1);
            std::string id, name, gender, category, tag;
            if (!extractJsonString(obj, "id", id) || trim(id).empty()) extractJsonString(obj, "style_id", id);
            id = trim(id);
            if (!id.empty() && seen.insert(id).second) {
                extractJsonString(obj, "name", name);
                extractJsonString(obj, "gender", gender);
                extractJsonString(obj, "category", category);
                extractJsonString(obj, "tag", tag);
                if (trim(name).empty()) name = id;
                cat.voices.push_back({id, trim(name), trim(gender), trim(category), trim(tag)});
            }
            i = endObj + 1;
        } else {
            ++i;
        }
    }
    return cat;
}

static inline std::vector<std::string> parseModelsJson(const std::string& raw) {
    std::vector<std::string> all, tts;
    size_t dp = raw.find("\"data\"");
    size_t openBr = (dp != std::string::npos) ? raw.find('[', dp) : raw.find('[');
    if (openBr == std::string::npos) return {};
    size_t closeBr = findMatchingBracket(raw, openBr, '[', ']');
    if (closeBr == std::string::npos) return {};
    std::unordered_set<std::string> seen;
    size_t i = openBr + 1;
    while (i < closeBr) {
        while (i < closeBr && (std::isspace(static_cast<unsigned char>(raw[i])) || raw[i] == ',')) ++i;
        if (i >= closeBr) break;
        if (raw[i] == '{') {
            size_t eo = findMatchingBracket(raw, i, '{', '}');
            if (eo == std::string::npos || eo > closeBr) break;
            std::string id;
            if (extractJsonString(raw.substr(i, eo - i + 1), "id", id)) {
                id = trim(id);
                if (!id.empty() && seen.insert(id).second) {
                    all.push_back(id);
                    std::string lo = toLower(id);
                    if (lo.find("tts") != std::string::npos || lo.find("speech") != std::string::npos ||
                        lo.find("audio") != std::string::npos || lo.find("kokoro") != std::string::npos ||
                        lo.find("cosy") != std::string::npos || lo.find("fish") != std::string::npos) {
                        tts.push_back(id);
                    }
                }
            }
            i = eo + 1;
        } else {
            ++i;
        }
    }
    if (!tts.empty()) return tts;
    return all.size() <= 20 ? all : std::vector<std::string>{};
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

    // Semantic version comparison
    check("isVersionNewer semantic version comparison",
          isVersionNewer("v1.3.0", "1.2.0") &&
          isVersionNewer("1.2.1", "1.2.0") &&
          !isVersionNewer("1.2.0", "1.2.0") &&
          !isVersionNewer("1.1.9", "1.2.0"));

    // CLI executable guard + voice discovery JSON + models JSON + CLI voice/appId round-trip
    bool cliExecOk = (extractDirectCliExecutable(R"(C:\tools\tts.exe)") == R"(C:\tools\tts.exe)") &&
                     (extractDirectCliExecutable(R"("C:\Program Files\MyTTS\tts.exe" --fast)") == R"(C:\Program Files\MyTTS\tts.exe)") &&
                     extractDirectCliExecutable("echo hi | more").empty() &&
                     extractDirectCliExecutable("say.exe hello").empty() &&
                     extractDirectCliExecutable("foo && bar").empty();
    CliVoiceCatalog cliCat = parseCliVoicesJson(
        R"({"default_voice":"auto","featured":["auto","v1"],"voices":[{"id":"auto","name":"Follow Client","category":"Sync"},{"style_id":"v1","name":"Sunny","gender":"Female","category":"Female","tag":"Youth"},{"id":"v1","name":"Dup"}]})");
    CliVoiceCatalog oaiCat = parseCliVoicesJson(R"({"voices":["zf_xiaobei",{"id":"zm_yunxi","name":"Yunxi","gender":"Male"}]})");
    auto models = parseModelsJson(R"({"data":[{"id":"gpt-4o"},{"id":"kokoro-tts-v1"}]})");
    AppConfig cliCfg;
    VoiceProfile cliP;
    cliP.id = "cli-1"; cliP.name = "Local TTS"; cliP.provider = Provider::CLI;
    cliP.command = R"(C:\tools\tts.exe)"; cliP.voice = "zh_female_yangguangtianmei_uranus_bigtts"; cliP.appId = "app-99";
    VoiceProfile cliDef;
    cliDef.id = "cli-2"; cliDef.name = "Default"; cliDef.provider = Provider::CLI; cliDef.command = "tts.exe";
    cliCfg.profiles = {cliP, cliDef};
    cliCfg.selectedProfileId = "cli-1";
    AppConfig cliDec = AppConfig::fromJson(cliCfg.toJson());
    check("CLI voice discovery, models probe & CLI voice/appId round-trip",
          cliExecOk &&
          cliCat.defaultVoice == "auto" &&
          cliCat.featured.size() == 2 &&
          cliCat.voices.size() == 2 &&
          cliCat.voices[1].id == "v1" &&
          cliCat.voices[1].category == "Female" &&
          cliCat.voices[1].tag == "Youth" &&
          oaiCat.voices.size() == 2 &&
          models == std::vector<std::string>({"kokoro-tts-v1"}) &&
          cliDec.profiles.size() == 2 &&
          cliDec.profiles[0].effectiveCLIVoice() == "zh_female_yangguangtianmei_uranus_bigtts" &&
          cliDec.profiles[0].appId == "app-99" &&
          cliDec.profiles[1].effectiveCLIVoice().empty());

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

// MARK: - WaveOut Real-Time 24kHz Mono PCM Player (Deadlock-Free Reap Queue)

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
        inFlight_ = 0;
        bufferedBytes_ = 0;
        if (waveOutOpen(&hwo_, WAVE_MAPPER, &wf, reinterpret_cast<DWORD_PTR>(&WaveOutPlayer::waveProc),
                        reinterpret_cast<DWORD_PTR>(this), CALLBACK_FUNCTION) != MMSYSERR_NOERROR) {
            hwo_ = nullptr;
            return false;
        }
        return true;
    }

    size_t bufferedBytes() const { return bufferedBytes_.load(); }

    void reapDone() {
        std::lock_guard<std::mutex> lk(mu_);
        if (hwo_) reapDoneFor(hwo_);
    }

    void feed(const std::vector<int16_t>& samples) {
        if (samples.empty() || stopped_) return;
        std::lock_guard<std::mutex> lk(mu_);
        if (!hwo_ || stopped_) return;
        reapDoneFor(hwo_);
        auto* blk = new Block();
        blk->data = samples;
        blk->hdr.lpData = reinterpret_cast<LPSTR>(blk->data.data());
        blk->hdr.dwBufferLength = DWORD(blk->data.size() * sizeof(int16_t));
        blk->hdr.dwUser = reinterpret_cast<DWORD_PTR>(blk);
        if (waveOutPrepareHeader(hwo_, &blk->hdr, sizeof(WAVEHDR)) == MMSYSERR_NOERROR) {
            bufferedBytes_ += blk->hdr.dwBufferLength;
            ++inFlight_;
            if (waveOutWrite(hwo_, &blk->hdr, sizeof(WAVEHDR)) != MMSYSERR_NOERROR) {
                --inFlight_;
                subBuffered(blk->hdr.dwBufferLength);
                waveOutUnprepareHeader(hwo_, &blk->hdr, sizeof(WAVEHDR));
                delete blk;
            }
        } else {
            delete blk;
        }
    }

    void waitDrain(const std::atomic<bool>& cancelFlag) {
        while (!cancelFlag.load() && inFlight_.load() > 0) {
            reapDone();
            Sleep(20);
        }
        reapDone();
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
            reapDoneFor(h);
            waveOutClose(h);
        } else {
            std::vector<Block*> leftover;
            {
                std::lock_guard<std::mutex> dlk(doneMu_);
                leftover.swap(doneBlocks_);
            }
            for (auto* blk : leftover) delete blk;
        }
        inFlight_ = 0;
        bufferedBytes_ = 0;
    }

private:
    struct Block {
        WAVEHDR hdr{};
        std::vector<int16_t> data;
    };

    void subBuffered(size_t n) {
        size_t cur = bufferedBytes_.load();
        while (true) {
            size_t next = (cur > n) ? (cur - n) : 0;
            if (bufferedBytes_.compare_exchange_weak(cur, next)) break;
        }
    }

    void reapDoneFor(HWAVEOUT h) {
        std::vector<Block*> ready;
        {
            std::lock_guard<std::mutex> dlk(doneMu_);
            ready.swap(doneBlocks_);
        }
        for (auto* blk : ready) {
            if (h) waveOutUnprepareHeader(h, &blk->hdr, sizeof(WAVEHDR));
            delete blk;
        }
    }

    static void CALLBACK waveProc(HWAVEOUT, UINT msg, DWORD_PTR inst, DWORD_PTR p1, DWORD_PTR) {
        if (msg == WOM_DONE) {
            auto* self = reinterpret_cast<WaveOutPlayer*>(inst);
            auto* hdr = reinterpret_cast<WAVEHDR*>(p1);
            if (self && hdr) {
                auto* blk = reinterpret_cast<Block*>(hdr->dwUser);
                self->subBuffered(hdr->dwBufferLength);
                if (self->inFlight_ > 0) --self->inFlight_;
                if (blk) {
                    std::lock_guard<std::mutex> dlk(self->doneMu_);
                    self->doneBlocks_.push_back(blk);
                }
            }
        }
    }

    std::mutex mu_;
    HWAVEOUT hwo_ = nullptr;
    std::mutex doneMu_;
    std::vector<Block*> doneBlocks_;
    std::atomic<bool> stopped_{false};
    std::atomic<int> inFlight_{0};
    std::atomic<size_t> bufferedBytes_{0};
};

// MARK: - WinHTTP Helpers (Session Reuse + GET JSON)

static bool winHttpPostStream(
    const std::string& urlStr,
    const std::vector<std::pair<std::string, std::string>>& headers,
    const std::string& body,
    const std::atomic<bool>& cancel,
    const std::function<void(const uint8_t*, size_t)>& onData,
    int& outStatus,
    std::string& outErr,
    HINTERNET hSharedSess = nullptr)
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

    HINTERNET hSess = hSharedSess;
    bool ownSess = (hSess == nullptr);
    if (ownSess) {
        hSess = WinHttpOpen(L"VoxTap-Windows/1.2.0", WINHTTP_ACCESS_TYPE_AUTOMATIC_PROXY,
                            WINHTTP_NO_PROXY_NAME, WINHTTP_NO_PROXY_BYPASS, 0);
        if (!hSess) { outErr = "WinHttpOpen failed"; return false; }
        WinHttpSetTimeouts(hSess, 10000, 15000, 30000, 35000);
    }
    HINTERNET hConn = WinHttpConnect(hSess, host, uc.nPort, 0);
    if (!hConn) {
        if (ownSess) WinHttpCloseHandle(hSess);
        outErr = "Connection failed";
        return false;
    }

    DWORD flags = (uc.nScheme == INTERNET_SCHEME_HTTPS) ? WINHTTP_FLAG_SECURE : 0;
    HINTERNET hReq = WinHttpOpenRequest(hConn, L"POST", path, nullptr, WINHTTP_NO_REFERER,
                                        WINHTTP_DEFAULT_ACCEPT_TYPES, flags);
    if (!hReq) {
        WinHttpCloseHandle(hConn);
        if (ownSess) WinHttpCloseHandle(hSess);
        outErr = "OpenRequest failed";
        return false;
    }

    std::wstring hdrs;
    for (const auto& kv : headers) {
        hdrs += utf8ToWide(kv.first + ": " + kv.second + "\r\n");
    }
    BOOL sent = WinHttpSendRequest(hReq, hdrs.empty() ? WINHTTP_NO_ADDITIONAL_HEADERS : hdrs.c_str(),
                                   DWORD(hdrs.size()),
                                   const_cast<char*>(body.data()), DWORD(body.size()), DWORD(body.size()), 0);
    if (!sent || !WinHttpReceiveResponse(hReq, nullptr)) {
        outErr = "Network request failed";
        WinHttpCloseHandle(hReq); WinHttpCloseHandle(hConn);
        if (ownSess) WinHttpCloseHandle(hSess);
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
    if (ownSess) WinHttpCloseHandle(hSess);

    if (cancel.load()) return false;
    if (outStatus != 200) {
        outErr = "HTTP " + std::to_string(outStatus) + (errBody.empty() ? "" : (": " + errBody.substr(0, 160)));
        return false;
    }
    return true;
}

static bool winHttpGetJson(
    const std::string& urlStr,
    const std::vector<std::pair<std::string, std::string>>& headers,
    int& outStatus,
    std::string& outBody,
    int timeoutMs = 8000)
{
    outStatus = 0;
    outBody.clear();
    std::wstring wurl = utf8ToWide(urlStr);
    URL_COMPONENTS uc{};
    uc.dwStructSize = sizeof(uc);
    wchar_t host[256] = {}, path[2048] = {};
    uc.lpszHostName = host; uc.dwHostNameLength = 256;
    uc.lpszUrlPath = path; uc.dwUrlPathLength = 2048;
    if (!WinHttpCrackUrl(wurl.c_str(), DWORD(wurl.size()), 0, &uc)) return false;

    HINTERNET hSess = WinHttpOpen(L"VoxTap-Windows/1.2.0", WINHTTP_ACCESS_TYPE_AUTOMATIC_PROXY,
                                  WINHTTP_NO_PROXY_NAME, WINHTTP_NO_PROXY_BYPASS, 0);
    if (!hSess) return false;
    WinHttpSetTimeouts(hSess, timeoutMs, timeoutMs, timeoutMs, timeoutMs);
    HINTERNET hConn = WinHttpConnect(hSess, host, uc.nPort, 0);
    if (!hConn) { WinHttpCloseHandle(hSess); return false; }

    DWORD flags = (uc.nScheme == INTERNET_SCHEME_HTTPS) ? WINHTTP_FLAG_SECURE : 0;
    HINTERNET hReq = WinHttpOpenRequest(hConn, L"GET", path, nullptr, WINHTTP_NO_REFERER,
                                        WINHTTP_DEFAULT_ACCEPT_TYPES, flags);
    if (!hReq) { WinHttpCloseHandle(hConn); WinHttpCloseHandle(hSess); return false; }

    std::wstring hdrs = L"Accept: application/json\r\n";
    for (const auto& kv : headers) {
        hdrs += utf8ToWide(kv.first + ": " + kv.second + "\r\n");
    }
    BOOL ok = WinHttpSendRequest(hReq, hdrs.c_str(), DWORD(hdrs.size()), nullptr, 0, 0, 0)
           && WinHttpReceiveResponse(hReq, nullptr);
    if (!ok) {
        WinHttpCloseHandle(hReq); WinHttpCloseHandle(hConn); WinHttpCloseHandle(hSess);
        return false;
    }

    DWORD status = 0, sz = sizeof(status);
    WinHttpQueryHeaders(hReq, WINHTTP_QUERY_STATUS_CODE | WINHTTP_QUERY_FLAG_NUMBER,
                        WINHTTP_HEADER_NAME_BY_INDEX, &status, &sz, WINHTTP_NO_HEADER_INDEX);
    outStatus = int(status);

    char buf[8192];
    DWORD avail = 0;
    while (WinHttpQueryDataAvailable(hReq, &avail) && avail > 0 && outBody.size() < 2 * 1024 * 1024) {
        DWORD toRead = std::min<DWORD>(avail, sizeof(buf));
        DWORD got = 0;
        if (!WinHttpReadData(hReq, buf, toRead, &got) || got == 0) break;
        outBody.append(buf, got);
    }
    WinHttpCloseHandle(hReq);
    WinHttpCloseHandle(hConn);
    WinHttpCloseHandle(hSess);
    return outStatus >= 200 && outStatus < 300;
}

static std::vector<wchar_t> buildCliEnvBlock(double speedVal, size_t chunkIdx, const std::string& voiceVal) {
    std::vector<std::wstring> entries;
    if (LPWCH env = GetEnvironmentStringsW()) {
        const wchar_t* p = env;
        while (*p) {
            std::wstring item(p);
            p += item.size() + 1;
            std::wstring up = item;
            for (auto& ch : up) if (ch >= L'a' && ch <= L'z') ch = wchar_t(ch - L'a' + L'A');
            if (up.rfind(L"VOXTAP_SPEED=", 0) == 0 ||
                up.rfind(L"VOXTAP_CHUNK_INDEX=", 0) == 0 ||
                up.rfind(L"VOXTAP_VOICE=", 0) == 0) {
                continue;
            }
            entries.push_back(std::move(item));
        }
        FreeEnvironmentStringsW(env);
    }
    char spBuf[32];
    std::snprintf(spBuf, sizeof(spBuf), "%.2f", snapSpeed(speedVal));
    entries.push_back(L"VOXTAP_SPEED=" + utf8ToWide(spBuf));
    entries.push_back(L"VOXTAP_CHUNK_INDEX=" + std::to_wstring(chunkIdx));
    if (!trim(voiceVal).empty()) {
        entries.push_back(L"VOXTAP_VOICE=" + utf8ToWide(trim(voiceVal)));
    }
    std::vector<wchar_t> block;
    for (const auto& e : entries) {
        block.insert(block.end(), e.begin(), e.end());
        block.push_back(L'\0');
    }
    block.push_back(L'\0');
    return block;
}

static bool probeCliVoicesWindows(const std::string& rawCmd, bool syncMode, CliVoiceCatalog& outCat, std::string& outErr) {
    outCat = CliVoiceCatalog{};
    outErr.clear();
    std::string exe = extractDirectCliExecutable(rawCmd);
    if (exe.empty()) {
        outErr = "Command is not a direct executable";
        return false;
    }

    SECURITY_ATTRIBUTES sa{sizeof(sa), nullptr, TRUE};
    HANDLE hNull = CreateFileW(L"NUL", GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE, &sa, OPEN_EXISTING, 0, nullptr);
    HANDLE outR = nullptr, outW = nullptr, errR = nullptr, errW = nullptr;
    if (!CreatePipe(&outR, &outW, &sa, 0) || !CreatePipe(&errR, &errW, &sa, 0)) {
        if (hNull != INVALID_HANDLE_VALUE) CloseHandle(hNull);
        if (outR) CloseHandle(outR);
        if (outW) CloseHandle(outW);
        if (errR) CloseHandle(errR);
        if (errW) CloseHandle(errW);
        outErr = "CreatePipe failed";
        return false;
    }
    SetHandleInformation(outR, HANDLE_FLAG_INHERIT, 0);
    SetHandleInformation(errR, HANDLE_FLAG_INHERIT, 0);

    STARTUPINFOW si{};
    si.cb = sizeof(si);
    si.dwFlags = STARTF_USESTDHANDLES | STARTF_USESHOWWINDOW;
    si.wShowWindow = SW_HIDE;
    si.hStdInput = (hNull != INVALID_HANDLE_VALUE) ? hNull : nullptr;
    si.hStdOutput = outW;
    si.hStdError = errW;

    PROCESS_INFORMATION pi{};
    std::wstring cmdline = L"\"" + utf8ToWide(exe) + L"\" " + (syncMode ? L"--sync-voices" : L"--list-voices");
    BOOL ok = CreateProcessW(nullptr, &cmdline[0], nullptr, nullptr, TRUE, CREATE_NO_WINDOW, nullptr, nullptr, &si, &pi);
    if (hNull != INVALID_HANDLE_VALUE) CloseHandle(hNull);
    CloseHandle(outW);
    CloseHandle(errW);
    if (!ok) {
        CloseHandle(outR);
        CloseHandle(errR);
        outErr = "Failed to launch CLI binary";
        return false;
    }

    std::string stdoutBuf, stderrBuf;
    std::thread tOut([&]() {
        char buf[8192];
        DWORD got = 0;
        while (ReadFile(outR, buf, sizeof(buf), &got, nullptr) && got > 0) {
            if (stdoutBuf.size() < 4 * 1024 * 1024) stdoutBuf.append(buf, got);
        }
        CloseHandle(outR);
    });
    std::thread tErr([&]() {
        char buf[1024];
        DWORD got = 0;
        while (ReadFile(errR, buf, sizeof(buf), &got, nullptr) && got > 0) {
            if (stderrBuf.size() < 512) stderrBuf.append(buf, got);
        }
        CloseHandle(errR);
    });

    DWORD timeoutMs = syncMode ? 25000 : 3000;
    DWORD waitRc = WaitForSingleObject(pi.hProcess, timeoutMs);
    bool timedOut = (waitRc == WAIT_TIMEOUT);
    if (timedOut) {
        TerminateProcess(pi.hProcess, 1);
        WaitForSingleObject(pi.hProcess, 1000);
    }
    DWORD exitCode = 1;
    GetExitCodeProcess(pi.hProcess, &exitCode);
    CloseHandle(pi.hProcess);
    CloseHandle(pi.hThread);
    if (tOut.joinable()) tOut.join();
    if (tErr.joinable()) tErr.join();

    if (timedOut) {
        outErr = "CLI voice probe timed out";
        return false;
    }
    outCat = parseCliVoicesJson(stdoutBuf);
    if (outCat.voices.empty()) {
        std::string se = trim(stderrBuf);
        outErr = !se.empty() ? se : (exitCode != 0 ? "CLI exited with error" : "No voices returned");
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

        // Reuse one WinHTTP session across all chunks for TLS / HTTP keep-alive
        HINTERNET hSess = nullptr;
        if (prof.provider != Provider::CLI) {
            hSess = WinHttpOpen(L"VoxTap-Windows/1.2.0", WINHTTP_ACCESS_TYPE_AUTOMATIC_PROXY,
                                WINHTTP_NO_PROXY_NAME, WINHTTP_NO_PROXY_BYPASS, 0);
            if (hSess) WinHttpSetTimeouts(hSess, 10000, 15000, 30000, 35000);
        }

        WSOLAStretcher stretcher;
        bool gotAnyAudio = false;
        std::string activeGeminiModel = trim(prof.model).empty() ? "gemini-3.8-flash-lite-tts" : trim(prof.model);
        static constexpr size_t kHighWaterBytes = 24000 * 2 * 15; // ~15s buffered audio ceiling

        for (size_t idx = 0; idx < chunks.size() && !cancel_.load(); ++idx) {
            if (idx >= 2) {
                while (!cancel_.load() && player->bufferedBytes() > kHighWaterBytes) {
                    player->reapDone();
                    Sleep(40);
                }
                if (cancel_.load()) break;
            }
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
                ok = winHttpPostStream(trim(prof.url), h, body, cancel_, emitPCM, httpStatus, reqErr, hSess);
            } else if (prof.provider == Provider::XAI) {
                std::string lang = trim(prof.model).empty() ? "auto" : trim(prof.model);
                std::vector<std::pair<std::string, std::string>> h = {
                    {"Content-Type", "application/json"},
                    {"Authorization", "Bearer " + trim(prof.apiKey)}
                };
                std::string body = "{\"text\":\"" + jsonEscape(piece) + "\",\"voice_id\":\"" + jsonEscape(prof.voice) +
                                   "\",\"language\":\"" + jsonEscape(lang) +
                                   "\",\"output_format\":{\"codec\":\"pcm\",\"sample_rate\":24000}}";
                ok = winHttpPostStream("https://api.x.ai/v1/tts", h, body, cancel_, emitPCM, httpStatus, reqErr, hSess);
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
                    ok = winHttpPostStream(url, h, body, cancel_, feedLineStream, httpStatus, reqErr, hSess);
                } else {
                    std::vector<std::pair<std::string, std::string>> h = {
                        {"Content-Type", "application/json"},
                        {"X-Api-Resource-Id", "seed-tts-2.0"}
                    };
                    std::string aid = trim(prof.appId), key = trim(prof.apiKey);
                    if (!aid.empty() && aid != key) {
                        h.push_back({"X-Api-App-Key", aid});
                        h.push_back({"X-Api-Access-Key", key});
                    } else {
                        h.push_back({"X-Api-Key", key});
                    }
                    std::string body = "{\"user\":{\"uid\":\"voxtap\"},\"req_params\":{\"text\":\"" + jsonEscape(piece) +
                                       "\",\"speaker\":\"" + jsonEscape(prof.voice) +
                                       "\",\"audio_params\":{\"format\":\"pcm\",\"sample_rate\":24000}}}";
                    ok = winHttpPostStream("https://openspeech.bytedance.com/api/v3/tts/unidirectional", h, body, cancel_, feedLineStream, httpStatus, reqErr, hSess);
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
                ok = winHttpPostStream(url, h, body, cancel_, feedLineStream, httpStatus, reqErr, hSess);
                if (!lineBuf.empty()) feedLine(lineBuf);
            } else if (prof.provider == Provider::Gemini) {
                static const char* kGeminiPool[3] = {
                    "gemini-3.8-flash-lite-tts",
                    "gemini-3.8-flash-tts",
                    "gemini-3.1-flash-tts-preview"
                };
                std::vector<std::string> candidates = {activeGeminiModel};
                for (const char* fm : kGeminiPool) {
                    if (activeGeminiModel != fm) candidates.emplace_back(fm);
                }
                std::string url = "https://generativelanguage.googleapis.com/v1beta/interactions";
                std::vector<std::pair<std::string, std::string>> h = {
                    {"Content-Type", "application/json"},
                    {"x-goog-api-key", trim(prof.apiKey)}
                };
                for (const auto& modelCand : candidates) {
                    if (cancel_.load()) break;
                    lineBuf.clear(); streamErr.clear(); reqErr.clear(); httpStatus = 0;
                    std::string body = "{\"model\":\"" + jsonEscape(modelCand) +
                                       "\",\"input\":[{\"type\":\"user_input\",\"content\":[{\"type\":\"text\",\"text\":\"" + jsonEscape(piece) + "\"}]}],"
                                       "\"response_format\":{\"type\":\"audio\"},\"generation_config\":{\"speech_config\":[{\"voice\":\"" +
                                       jsonEscape(prof.voice) + "\"}]},\"stream\":true}";
                    ok = winHttpPostStream(url, h, body, cancel_, feedLineStream, httpStatus, reqErr, hSess);
                    if (!lineBuf.empty()) feedLine(lineBuf);
                    if (ok && streamErr.empty() && chunkGot) {
                        activeGeminiModel = modelCand;
                        break;
                    }
                    if (httpStatus != 429 || chunkGot) break;
                }
            } else if (prof.provider == Provider::CLI) {
                ok = runCliPipe(prof, piece, idx, emitPCM, reqErr);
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

        if (hSess) WinHttpCloseHandle(hSess);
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

    bool runCliPipe(const VoiceProfile& prof, const std::string& text, size_t chunkIdx,
                    const std::function<void(const uint8_t*, size_t)>& onData, std::string& errOut) {
        SECURITY_ATTRIBUTES sa{sizeof(sa), nullptr, TRUE};
        HANDLE inR = nullptr, inW = nullptr, outR = nullptr, outW = nullptr, errR = nullptr, errW = nullptr;
        if (!CreatePipe(&inR, &inW, &sa, 0) || !CreatePipe(&outR, &outW, &sa, 0) || !CreatePipe(&errR, &errW, &sa, 0)) {
            if (inR) CloseHandle(inR); if (inW) CloseHandle(inW);
            if (outR) CloseHandle(outR); if (outW) CloseHandle(outW);
            if (errR) CloseHandle(errR); if (errW) CloseHandle(errW);
            errOut = "CreatePipe failed";
            return false;
        }
        SetHandleInformation(inW, HANDLE_FLAG_INHERIT, 0);
        SetHandleInformation(outR, HANDLE_FLAG_INHERIT, 0);
        SetHandleInformation(errR, HANDLE_FLAG_INHERIT, 0);

        STARTUPINFOW si{}; si.cb = sizeof(si);
        si.dwFlags = STARTF_USESTDHANDLES | STARTF_USESHOWWINDOW;
        si.wShowWindow = SW_HIDE;
        si.hStdInput = inR;
        si.hStdOutput = outW;
        si.hStdError = errW; // Strictly isolated from stdout PCM stream
        PROCESS_INFORMATION pi{};
        std::wstring cmdline = L"cmd.exe /d /s /c \"" + utf8ToWide(prof.command) + L"\"";
        std::vector<wchar_t> envBlock = buildCliEnvBlock(liveSpeed_.load(), chunkIdx, prof.effectiveCLIVoice());
        BOOL ok = CreateProcessW(nullptr, &cmdline[0], nullptr, nullptr, TRUE,
                                 CREATE_NO_WINDOW | CREATE_UNICODE_ENVIRONMENT,
                                 envBlock.data(), nullptr, &si, &pi);
        CloseHandle(inR); CloseHandle(outW); CloseHandle(errW);
        if (!ok) {
            CloseHandle(inW); CloseHandle(outR); CloseHandle(errR);
            errOut = "Failed to launch command";
            return false;
        }

        // Write UTF-8 stdin on a worker thread so large chunks cannot deadlock with stdout
        std::thread tWrite([inW, text]() {
            size_t off = 0;
            while (off < text.size()) {
                DWORD written = 0;
                if (!WriteFile(inW, text.data() + off, DWORD(text.size() - off), &written, nullptr) || written == 0) break;
                off += written;
            }
            CloseHandle(inW);
        });

        // Drain stderr independently so diagnostic logs never block or corrupt PCM audio
        std::string stderrBuf;
        std::thread tErr([errR, &stderrBuf]() {
            char buf[1024];
            DWORD got = 0;
            while (ReadFile(errR, buf, sizeof(buf), &got, nullptr) && got > 0) {
                if (stderrBuf.size() < 512) stderrBuf.append(buf, got);
            }
            CloseHandle(errR);
        });

        uint8_t buf[8192];
        DWORD got = 0;
        size_t totalAudioBytes = 0;
        while (!cancel_.load() && ReadFile(outR, buf, sizeof(buf), &got, nullptr) && got > 0) {
            totalAudioBytes += got;
            onData(buf, got);
        }
        if (cancel_.load()) TerminateProcess(pi.hProcess, 1);
        WaitForSingleObject(pi.hProcess, 1500);
        DWORD exitCode = 0;
        GetExitCodeProcess(pi.hProcess, &exitCode);
        CloseHandle(outR);
        CloseHandle(pi.hProcess);
        CloseHandle(pi.hThread);
        if (tWrite.joinable()) tWrite.join();
        if (tErr.joinable()) tErr.join();

        if (!cancel_.load() && totalAudioBytes == 0) {
            std::string se = trim(stderrBuf);
            if (!se.empty()) errOut = se.substr(0, 180);
            else if (exitCode != 0) errOut = "Command exited with code " + std::to_string(exitCode);
        }
        return !cancel_.load() && totalAudioBytes > 0;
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

// MARK: - Selection Capture & Non-Destructive Clipboard Relay (with Explorer Desktop Guard)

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

struct SavedClipFormat {
    UINT fmt;
    std::vector<uint8_t> bytes;
};

static bool isMemoryClipboardFormat(UINT fmt, UINT fmtExcl, UINT fmtHist) {
    if (fmt == 0 || fmt == fmtExcl || fmt == fmtHist) return false;
    if (fmt == CF_BITMAP || fmt == CF_METAFILEPICT || fmt == CF_SYLK || fmt == CF_DIF ||
        fmt == CF_TIFF || fmt == CF_PALETTE || fmt == CF_PENDATA || fmt == CF_ENHMETAFILE ||
        fmt == CF_OWNERDISPLAY || fmt == CF_DSPTEXT || fmt == CF_DSPBITMAP ||
        fmt == CF_DSPMETAFILEPICT || fmt == CF_DSPENHMETAFILE) return false;
    if ((fmt >= CF_GDIOBJFIRST && fmt <= CF_GDIOBJLAST) ||
        (fmt >= CF_PRIVATEFIRST && fmt <= CF_PRIVATELAST)) return false;
    return true;
}

static std::vector<SavedClipFormat> snapshotClipboard() {
    std::vector<SavedClipFormat> saved;
    if (!OpenClipboard(nullptr)) return saved;
    UINT fmtExcl = RegisterClipboardFormatW(L"ExcludeClipboardContentFromMonitorProcessing");
    UINT fmtHist = RegisterClipboardFormatW(L"CanIncludeInClipboardHistory");
    size_t totalBytes = 0;
    UINT fmt = 0;
    while ((fmt = EnumClipboardFormats(fmt)) != 0) {
        if (!isMemoryClipboardFormat(fmt, fmtExcl, fmtHist)) continue;
        HANDLE h = GetClipboardData(fmt);
        if (!h) continue;
        SIZE_T sz = GlobalSize(h);
        if (sz == 0 || sz > 4 * 1024 * 1024 || totalBytes + sz > 8 * 1024 * 1024) continue;
        void* p = GlobalLock(h);
        if (p) {
            SavedClipFormat item{fmt, std::vector<uint8_t>(sz)};
            std::memcpy(item.bytes.data(), p, sz);
            GlobalUnlock(h);
            totalBytes += sz;
            saved.push_back(std::move(item));
        }
    }
    CloseClipboard();
    return saved;
}

static void restoreClipboard(const std::vector<SavedClipFormat>& saved) {
    if (!OpenClipboard(nullptr)) return;
    EmptyClipboard();
    for (const auto& item : saved) {
        if (item.bytes.empty()) continue;
        HGLOBAL h = GlobalAlloc(GMEM_MOVEABLE, item.bytes.size());
        if (h) {
            void* p = GlobalLock(h);
            if (p) {
                std::memcpy(p, item.bytes.data(), item.bytes.size());
                GlobalUnlock(h);
                if (!SetClipboardData(item.fmt, h)) GlobalFree(h);
            } else {
                GlobalFree(h);
            }
        }
    }
    // Tag restore so Win+V Clipboard History & monitors ignore VoxTap's temporary capture
    UINT fmtExcl = RegisterClipboardFormatW(L"ExcludeClipboardContentFromMonitorProcessing");
    if (fmtExcl) {
        if (HGLOBAL h = GlobalAlloc(GMEM_MOVEABLE, sizeof(DWORD))) {
            if (void* p = GlobalLock(h)) { *static_cast<DWORD*>(p) = 1; GlobalUnlock(h); if (!SetClipboardData(fmtExcl, h)) GlobalFree(h); }
            else GlobalFree(h);
        }
    }
    UINT fmtHist = RegisterClipboardFormatW(L"CanIncludeInClipboardHistory");
    if (fmtHist) {
        if (HGLOBAL h = GlobalAlloc(GMEM_MOVEABLE, sizeof(DWORD))) {
            if (void* p = GlobalLock(h)) { *static_cast<DWORD*>(p) = 0; GlobalUnlock(h); if (!SetClipboardData(fmtHist, h)) GlobalFree(h); }
            else GlobalFree(h);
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
    auto savedClip = snapshotClipboard();
    DWORD before = GetClipboardSequenceNumber();
    INPUT inp[8]{};
    int n = 0;
    auto addKey = [&](WORD vk, DWORD fl) {
        inp[n].type = INPUT_KEYBOARD;
        inp[n].ki.wVk = vk;
        inp[n].ki.dwFlags = fl;
        ++n;
    };
    if (GetAsyncKeyState(VK_MENU) & 0x8000)  addKey(VK_MENU, KEYEVENTF_KEYUP);
    if (GetAsyncKeyState(VK_SHIFT) & 0x8000) addKey(VK_SHIFT, KEYEVENTF_KEYUP);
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
            restoreClipboard(savedClip);
            break;
        }
    }
    return trim(result);
}

// MARK: - Studio Emerald Tray Flyout, High-DPI & Global Hotkeys

#ifndef WM_DPICHANGED
#define WM_DPICHANGED 0x02E0
#endif

static constexpr UINT WM_TRAYICON          = WM_APP + 1;
static constexpr UINT WM_TRIGGER_MAIN      = WM_APP + 2;
static constexpr UINT WM_TRIGGER_CLIP      = WM_APP + 3;
static constexpr UINT WM_SPEECH_STATE      = WM_APP + 4;
static constexpr UINT WM_CLI_PROBE_DONE    = WM_APP + 5;
static constexpr UINT WM_OAI_PROBE_DONE    = WM_APP + 6;
static constexpr UINT WM_UPDATE_CHECK_DONE = WM_APP + 7;
static constexpr UINT ID_TIMER_ANIM        = 101;
static constexpr int  HK_ID_MAIN           = 1;
static constexpr int  HK_ID_CLIP           = 2;
static constexpr int  HK_ID_TEST           = 99;

static HWND g_mainHwnd = nullptr;
static HWND g_flyoutHwnd = nullptr;
static HWND g_inlineEdit = nullptr;
static WNDPROC g_origEditProc = nullptr;
static HBRUSH g_editBgBrush = nullptr;
static HFONT g_editFont = nullptr;
static HHOOK g_kbHook = nullptr;
static NOTIFYICONDATAW g_nid{};
static SpeechManager g_speech;
static std::string g_notice;

// Low-level single-modifier tap & shortcut recorder state
static std::atomic<bool> g_modDown{false};
static std::chrono::steady_clock::time_point g_modDownAt;
static std::atomic<int> g_recordingTarget{0}; // 0=none, 1=main shortcut, 2=clipboard shortcut
static std::string g_hotkeyStatus;

// Per-Monitor V2 DPI helpers
static UINT currentDpi(HWND hwnd) {
    if (HMODULE u32 = GetModuleHandleW(L"user32.dll")) {
        if (hwnd) {
            using FnWinDpi = UINT(WINAPI*)(HWND);
            if (auto fn = reinterpret_cast<FnWinDpi>(GetProcAddress(u32, "GetDpiForWindow"))) {
                UINT d = fn(hwnd);
                if (d >= 72 && d <= 480) return d;
            }
        }
        using FnSysDpi = UINT(WINAPI*)();
        if (auto fn = reinterpret_cast<FnSysDpi>(GetProcAddress(u32, "GetDpiForSystem"))) {
            UINT d = fn();
            if (d >= 72 && d <= 480) return d;
        }
    }
    return 96;
}

static inline int S(int px, UINT dpi) {
    return MulDiv(px, int(dpi), 96);
}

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
    if (nCode == HC_ACTION && g_cfg.hotkeyMode == "singleTap" && g_recordingTarget.load() == 0) {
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

static std::string formatKeyCombo(const KeyCombo& kc) {
    if (!kc.valid()) return "";
    std::string s;
    if (kc.mods & MOD_CONTROL) s += "Ctrl+";
    if (kc.mods & MOD_ALT)     s += "Alt+";
    if (kc.mods & MOD_SHIFT)   s += "Shift+";
    if (kc.mods & MOD_WIN)     s += "Win+";
    if (kc.vk >= VK_F1 && kc.vk <= VK_F20) {
        s += "F" + std::to_string(kc.vk - VK_F1 + 1);
    } else if ((kc.vk >= 'A' && kc.vk <= 'Z') || (kc.vk >= '0' && kc.vk <= '9')) {
        s.push_back(char(kc.vk));
    } else if (kc.vk == VK_SPACE) {
        s += "Space";
    } else if (kc.vk == VK_TAB) {
        s += "Tab";
    } else if (kc.vk == VK_RETURN) {
        s += "Enter";
    } else if (kc.vk == VK_BACK) {
        s += "Backspace";
    } else if (kc.vk == VK_DELETE) {
        s += "Delete";
    } else if (kc.vk == VK_INSERT) {
        s += "Insert";
    } else if (kc.vk == VK_HOME) {
        s += "Home";
    } else if (kc.vk == VK_END) {
        s += "End";
    } else if (kc.vk == VK_PRIOR) {
        s += "PgUp";
    } else if (kc.vk == VK_NEXT) {
        s += "PgDn";
    } else if (kc.vk == VK_UP) {
        s += "Up";
    } else if (kc.vk == VK_DOWN) {
        s += "Down";
    } else if (kc.vk == VK_LEFT) {
        s += "Left";
    } else if (kc.vk == VK_RIGHT) {
        s += "Right";
    } else {
        UINT ch = MapVirtualKeyW(kc.vk, MAPVK_VK_TO_CHAR) & 0xFFFF;
        if (ch >= 0x21 && ch < 0x7F) s.push_back(char(ch));
        else s += "Key";
    }
    return s;
}

static std::string hotkeyDisplay() {
    if (g_cfg.hotkeyMode == "combo" && g_cfg.hotkeyCombo.valid()) {
        return formatKeyCombo(g_cfg.hotkeyCombo);
    }
    std::string m = g_cfg.hotkeyMod;
    if (!m.empty()) m[0] = char(std::toupper(static_cast<unsigned char>(m[0])));
    return m;
}

// MARK: - Studio Emerald Flyout State, Editor & Async Probe State

enum class FlyoutRoute { Home, AddProviders, Editor, Hotkey, More };
static FlyoutRoute g_route = FlyoutRoute::Home;
static bool g_draggingSlider = false;
static bool g_suppressAutoHide = false;
static double g_animPhase = 0.0;
static RECT g_sliderRect{};
static constexpr int kFlyWBase = 352;

struct SuppressHideGuard {
    bool prev;
    SuppressHideGuard() : prev(g_suppressAutoHide) { g_suppressAutoHide = true; }
    ~SuppressHideGuard() { g_suppressAutoHide = prev; }
};

struct ClickZone {
    RECT rc;
    std::function<void()> action;
};
static std::vector<ClickZone> g_zones;

// In-app Profile Editor draft & async discovery state
static VoiceProfile g_draft;
static bool g_draftIsNew = true;
static std::string g_activeEditField; // "", "name", "url", "apiKey", "appId", "model", "voice", "command"
static std::string g_editorNotice;

static std::mutex g_asyncMu;
static std::atomic<uint64_t> g_probeGen{0};
static bool g_cliProbing = false;
static CliVoiceCatalog g_cliCatalog;
static std::string g_cliProbeStatus;
static bool g_oaiProbing = false;
static std::vector<DiscoveredVoice> g_oaiVoices;
static std::vector<std::string> g_oaiModels;
static std::string g_oaiProbeStatus;

// GitHub Update Checker state
enum class UpdateState { Idle, Checking, UpToDate, Available, Failed };
static UpdateState g_updateState = UpdateState::Idle;
static std::string g_latestVersionTag;

static void positionAndShowFlyout(bool show);
static void triggerCliVoiceProbe(bool syncMode);

static std::string maskSecret(const std::string& s) {
    std::string t = trim(s);
    if (t.empty()) return "";
    if (t.size() <= 8) return "\xE2\x80\xA2\xE2\x80\xA2\xE2\x80\xA2\xE2\x80\xA2\xE2\x80\xA2\xE2\x80\xA2";
    return t.substr(0, 4) + "\xE2\x80\xA2\xE2\x80\xA2\xE2\x80\xA2\xE2\x80\xA2" + t.substr(t.size() - 4);
}

static std::string* draftFieldPtr(const std::string& field) {
    if (field == "name")    return &g_draft.name;
    if (field == "url")     return &g_draft.url;
    if (field == "apiKey")  return &g_draft.apiKey;
    if (field == "appId")   return &g_draft.appId;
    if (field == "model")   return &g_draft.model;
    if (field == "voice")   return &g_draft.voice;
    if (field == "command") return &g_draft.command;
    return nullptr;
}

static void cancelInlineEdit() {
    g_activeEditField.clear();
    if (g_inlineEdit) ShowWindow(g_inlineEdit, SW_HIDE);
}

static void commitInlineEdit() {
    if (g_activeEditField.empty() || !g_inlineEdit) return;
    int len = GetWindowTextLengthW(g_inlineEdit);
    std::wstring buf(size_t(std::max(0, len)) + 1, L'\0');
    if (len > 0) GetWindowTextW(g_inlineEdit, &buf[0], len + 1);
    buf.resize(size_t(std::max(0, len)));
    std::string val = wideToUtf8(buf);
    std::string field = g_activeEditField;
    g_activeEditField.clear();
    ShowWindow(g_inlineEdit, SW_HIDE);
    if (std::string* dst = draftFieldPtr(field)) {
        bool changed = (*dst != val);
        *dst = val;
        if (field == "command" && changed && g_draft.provider == Provider::CLI) {
            triggerCliVoiceProbe(false);
        }
    }
    if (g_flyoutHwnd && IsWindowVisible(g_flyoutHwnd)) InvalidateRect(g_flyoutHwnd, nullptr, FALSE);
}

static void beginInlineEdit(const std::string& field, RECT rc, UINT dpi) {
    commitInlineEdit();
    std::string* src = draftFieldPtr(field);
    if (!src || !g_inlineEdit) return;
    g_activeEditField = field;
    if (g_editFont) DeleteObject(g_editFont);
    g_editFont = CreateFontW(-S(13, dpi), 0, 0, 0, FW_NORMAL, 0, 0, 0, DEFAULT_CHARSET, 0, 0, CLEARTYPE_QUALITY, 0, L"Segoe UI");
    SendMessageW(g_inlineEdit, WM_SETFONT, reinterpret_cast<WPARAM>(g_editFont), TRUE);
    std::wstring w = utf8ToWide(*src);
    SetWindowTextW(g_inlineEdit, w.c_str());
    int padY = S(5, dpi);
    int h = std::max(S(20, dpi), int(rc.bottom - rc.top) - padY * 2);
    MoveWindow(g_inlineEdit, rc.left + S(4, dpi), rc.top + padY, std::max(S(40, dpi), int(rc.right - rc.left) - S(8, dpi)), h, TRUE);
    ShowWindow(g_inlineEdit, SW_SHOW);
    SetFocus(g_inlineEdit);
    SendMessageW(g_inlineEdit, EM_SETSEL, 0, -1);
}

static LRESULT CALLBACK inlineEditSubProc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp) {
    if (msg == WM_KEYDOWN) {
        if (wp == VK_RETURN) {
            commitInlineEdit();
            return 0;
        }
        if (wp == VK_ESCAPE) {
            cancelInlineEdit();
            if (g_flyoutHwnd) { SetFocus(g_flyoutHwnd); InvalidateRect(g_flyoutHwnd, nullptr, FALSE); }
            return 0;
        }
        if (wp == 'A' && (GetKeyState(VK_CONTROL) & 0x8000)) {
            SendMessageW(hwnd, EM_SETSEL, 0, -1);
            return 0;
        }
    } else if (msg == WM_KILLFOCUS) {
        if (!g_activeEditField.empty()) commitInlineEdit();
    }
    return CallWindowProcW(g_origEditProc, hwnd, msg, wp, lp);
}

static void triggerCliVoiceProbe(bool syncMode) {
    std::string cmd = trim(g_draft.command);
    uint64_t gen = ++g_probeGen;
    {
        std::lock_guard<std::mutex> lk(g_asyncMu);
        g_cliProbing = true;
        g_cliProbeStatus = syncMode ? L("Syncing voices…", "正在同步音色…") : L("Probing voices…", "正在探测音色…");
        if (!syncMode) g_cliCatalog = CliVoiceCatalog{};
    }
    if (g_flyoutHwnd && IsWindowVisible(g_flyoutHwnd)) InvalidateRect(g_flyoutHwnd, nullptr, FALSE);

    std::thread([cmd, syncMode, gen]() {
        CliVoiceCatalog cat;
        std::string err;
        bool ok = probeCliVoicesWindows(cmd, syncMode, cat, err);
        {
            std::lock_guard<std::mutex> lk(g_asyncMu);
            if (g_probeGen.load() != gen) return;
            g_cliProbing = false;
            if (ok) {
                g_cliCatalog = std::move(cat);
                g_cliProbeStatus = std::to_string(g_cliCatalog.voices.size()) + " " + L("voices", "个音色");
            } else {
                g_cliProbeStatus = syncMode ? err : "";
            }
        }
        if (g_mainHwnd) PostMessageW(g_mainHwnd, WM_CLI_PROBE_DONE, 0, 0);
    }).detach();
}

static void triggerOpenAIProbe() {
    std::string baseUrl = trim(g_draft.url);
    std::string apiKey = trim(g_draft.apiKey);
    uint64_t gen = ++g_probeGen;
    {
        std::lock_guard<std::mutex> lk(g_asyncMu);
        g_oaiProbing = true;
        g_oaiProbeStatus = L("Probing…", "正在探测…");
    }
    if (g_flyoutHwnd && IsWindowVisible(g_flyoutHwnd)) InvalidateRect(g_flyoutHwnd, nullptr, FALSE);

    std::thread([baseUrl, apiKey, gen]() {
        // Derive /v1 base URL from .../v1/audio/speech
        std::string root = baseUrl;
        size_t pos = root.find("/audio/speech");
        if (pos != std::string::npos) root = root.substr(0, pos);
        while (!root.empty() && root.back() == '/') root.pop_back();

        std::vector<std::pair<std::string, std::string>> h;
        if (!apiKey.empty()) h.push_back({"Authorization", "Bearer " + apiKey});

        int stV = 0, stM = 0;
        std::string bodyV, bodyM;
        std::vector<DiscoveredVoice> voices;
        std::vector<std::string> models;
        if (!root.empty()) {
            if (winHttpGetJson(root + "/audio/voices", h, stV, bodyV, 5000)) {
                voices = parseCliVoicesJson(bodyV).voices;
            }
            if (winHttpGetJson(root + "/models", h, stM, bodyM, 5000)) {
                models = parseModelsJson(bodyM);
            }
        }
        {
            std::lock_guard<std::mutex> lk(g_asyncMu);
            if (g_probeGen.load() != gen) return;
            g_oaiProbing = false;
            g_oaiVoices = std::move(voices);
            g_oaiModels = std::move(models);
            if (!g_oaiVoices.empty() || !g_oaiModels.empty()) {
                g_oaiProbeStatus = std::to_string(g_oaiVoices.size()) + "v / " + std::to_string(g_oaiModels.size()) + "m";
            } else {
                g_oaiProbeStatus = L("No endpoints found", "未探测到列表");
            }
        }
        if (g_mainHwnd) PostMessageW(g_mainHwnd, WM_OAI_PROBE_DONE, 0, 0);
    }).detach();
}

static void triggerUpdateCheck() {
    {
        std::lock_guard<std::mutex> lk(g_asyncMu);
        if (g_updateState == UpdateState::Checking) return;
        g_updateState = UpdateState::Checking;
        g_latestVersionTag.clear();
    }
    if (g_flyoutHwnd && IsWindowVisible(g_flyoutHwnd)) InvalidateRect(g_flyoutHwnd, nullptr, FALSE);

    std::thread([]() {
        int st = 0;
        std::string body;
        bool ok = winHttpGetJson("https://api.github.com/repos/lianglive/voxtap/releases/latest", {}, st, body, 8000);
        std::string tag;
        if (ok) extractJsonString(body, "tag_name", tag);
        {
            std::lock_guard<std::mutex> lk(g_asyncMu);
            if (!ok || trim(tag).empty()) {
                g_updateState = UpdateState::Failed;
            } else if (isVersionNewer(tag, kAppVersion)) {
                g_updateState = UpdateState::Available;
                g_latestVersionTag = trim(tag);
            } else {
                g_updateState = UpdateState::UpToDate;
                g_latestVersionTag = trim(tag);
            }
        }
        if (g_mainHwnd) PostMessageW(g_mainHwnd, WM_UPDATE_CHECK_DONE, 0, 0);
    }).detach();
}

static void openEditorForNew(Provider p) {
    commitInlineEdit();
    bool isZh = (resolvedLang() == AppLang::Zh || resolvedLang() == AppLang::ZhHant);
    g_draft = VoiceProfile{};
    g_draft.id = "p-" + std::to_string(GetTickCount64());
    g_draft.provider = p;
    g_draft.name = g_cfg.nextDefaultName(p, false, isZh);
    if (p == Provider::OpenAI) {
        g_draft.url = "https://api.openai.com/v1/audio/speech";
        g_draft.model = "gpt-4o-mini-tts";
        g_draft.voice = "coral";
    } else if (p == Provider::XAI) {
        g_draft.url = "https://api.x.ai/v1/tts";
        g_draft.model = "auto";
        g_draft.voice = "eve";
    } else if (p == Provider::Volcengine) {
        g_draft.url = "";
        g_draft.model = "doubao-seed-tts-3.0";
        g_draft.voice = "multi_female_xiaohe_taiwan_v3_uranus_bigtts";
    } else if (p == Provider::MiniMax) {
        g_draft.url = "https://api.minimaxi.com/v1/t2a_v2";
        g_draft.model = "speech-2.8-hd";
        g_draft.voice = "female-tianmei";
    } else if (p == Provider::Gemini) {
        g_draft.url = "";
        g_draft.model = "gemini-3.8-flash-lite-tts";
        g_draft.voice = "Kore";
    } else if (p == Provider::CLI) {
        g_draft.url = "";
        g_draft.model = "";
        g_draft.voice = "";
        g_draft.command = "";
    }
    g_draftIsNew = true;
    g_editorNotice.clear();
    {
        std::lock_guard<std::mutex> lk(g_asyncMu);
        g_cliCatalog = CliVoiceCatalog{};
        g_cliProbeStatus.clear();
        g_oaiVoices.clear();
        g_oaiModels.clear();
        g_oaiProbeStatus.clear();
    }
    g_route = FlyoutRoute::Editor;
    positionAndShowFlyout(true);
}

static void openEditorForProfile(const VoiceProfile& p) {
    commitInlineEdit();
    g_draft = p;
    g_draftIsNew = false;
    g_editorNotice.clear();
    {
        std::lock_guard<std::mutex> lk(g_asyncMu);
        g_cliCatalog = CliVoiceCatalog{};
        g_cliProbeStatus.clear();
        g_oaiVoices.clear();
        g_oaiModels.clear();
        g_oaiProbeStatus.clear();
    }
    g_route = FlyoutRoute::Editor;
    positionAndShowFlyout(true);
    if (g_draft.provider == Provider::CLI && !trim(g_draft.command).empty()) {
        triggerCliVoiceProbe(false);
    }
}

static std::string providerKeyUrl(Provider p) {
    switch (p) {
        case Provider::OpenAI:     return "https://platform.openai.com/api-keys";
        case Provider::XAI:        return "https://console.x.ai/";
        case Provider::Volcengine: return "https://console.volcengine.com/speech/service/8";
        case Provider::MiniMax:    return "https://platform.minimaxi.com/user-center/basic-information/interface-key";
        case Provider::Gemini:     return "https://aistudio.google.com/apikey";
        case Provider::CLI:        return "";
    }
    return "";
}

static std::string voiceDisplayLabel(const VoiceProfile& p) {
    std::string id = (p.provider == Provider::CLI) ? p.effectiveCLIVoice() : trim(p.voice);
    if (p.provider == Provider::CLI) {
        if (id.empty()) return L("Default (CLI Built-in)", "默认（命令内置）");
        std::lock_guard<std::mutex> lk(g_asyncMu);
        for (const auto& v : g_cliCatalog.voices) {
            if (v.id == id) return v.name;
        }
        return id;
    }
    auto search = [&](const std::vector<VoicePreset>& list) -> std::string {
        for (const auto& vp : list) if (id == vp.id) return vp.label;
        return "";
    };
    std::string found;
    if (p.provider == Provider::XAI) found = search(grokVoices());
    else if (p.provider == Provider::OpenAI) found = search(openaiVoices());
    else if (p.provider == Provider::Gemini) found = search(geminiVoices());
    else if (p.provider == Provider::Volcengine) {
        bool isV2 = (toLower(p.model).find("2.0") != std::string::npos);
        found = search(isV2 ? volcV2Voices() : volcV3Voices());
    } else if (p.provider == Provider::MiniMax) found = search(minimaxVoices());
    return !found.empty() ? found : id;
}

static void showVoicePickerMenu(HWND hwnd) {
    commitInlineEdit();
    SuppressHideGuard guard;
    HMENU m = CreatePopupMenu();
    std::vector<std::string> ids;
    auto addItem = [&](HMENU target, const std::string& id, const std::string& label, bool checked) {
        UINT cmdId = 100 + UINT(ids.size());
        ids.push_back(id);
        AppendMenuW(target, MF_STRING | (checked ? MF_CHECKED : 0), cmdId, utf8ToWide(label).c_str());
    };

    if (g_draft.provider == Provider::CLI) {
        std::string cur = g_draft.effectiveCLIVoice();
        addItem(m, "", L("Default (CLI Built-in)", "默认（命令内置）"), cur.empty());
        CliVoiceCatalog cat;
        {
            std::lock_guard<std::mutex> lk(g_asyncMu);
            cat = g_cliCatalog;
        }
        if (!cat.voices.empty()) {
            AppendMenuW(m, MF_SEPARATOR, 0, nullptr);
            if (!cat.featured.empty()) {
                for (const auto& fid : cat.featured) {
                    for (const auto& v : cat.voices) {
                        if (v.id == fid) {
                            std::string lbl = v.name + (v.tag.empty() ? "" : (" · " + v.tag));
                            addItem(m, v.id, lbl, cur == v.id);
                            break;
                        }
                    }
                }
                AppendMenuW(m, MF_SEPARATOR, 0, nullptr);
            }
            if (cat.voices.size() <= 20) {
                for (const auto& v : cat.voices) {
                    std::string lbl = v.name + (v.tag.empty() ? "" : (" · " + v.tag));
                    addItem(m, v.id, lbl, cur == v.id);
                }
            } else {
                // Group into category submenus so 300+ voices stay easy to browse
                std::vector<std::string> cats;
                for (const auto& v : cat.voices) {
                    std::string c = v.category.empty() ? L("Voices", "音色") : v.category;
                    if (std::find(cats.begin(), cats.end(), c) == cats.end()) cats.push_back(c);
                }
                for (const auto& cName : cats) {
                    HMENU sub = CreatePopupMenu();
                    int count = 0;
                    for (const auto& v : cat.voices) {
                        std::string vc = v.category.empty() ? L("Voices", "音色") : v.category;
                        if (vc != cName) continue;
                        std::string lbl = v.name + (v.tag.empty() ? "" : (" · " + v.tag));
                        addItem(sub, v.id, lbl, cur == v.id);
                        ++count;
                    }
                    std::string subTitle = cName + " (" + std::to_string(count) + ")";
                    AppendMenuW(m, MF_POPUP, reinterpret_cast<UINT_PTR>(sub), utf8ToWide(subTitle).c_str());
                }
            }
        }
    } else {
        std::string cur = trim(g_draft.voice);
        auto addCatalog = [&](const std::vector<VoicePreset>& list) {
            for (const auto& vp : list) addItem(m, vp.id, vp.label, cur == vp.id);
        };
        if (g_draft.provider == Provider::XAI) addCatalog(grokVoices());
        else if (g_draft.provider == Provider::Gemini) addCatalog(geminiVoices());
        else if (g_draft.provider == Provider::Volcengine) {
            bool isV2 = (toLower(g_draft.model).find("2.0") != std::string::npos);
            addCatalog(isV2 ? volcV2Voices() : volcV3Voices());
        } else if (g_draft.provider == Provider::MiniMax) addCatalog(minimaxVoices());
        else if (g_draft.provider == Provider::OpenAI) {
            std::vector<DiscoveredVoice> probed;
            { std::lock_guard<std::mutex> lk(g_asyncMu); probed = g_oaiVoices; }
            if (!probed.empty()) {
                for (const auto& v : probed) {
                    std::string lbl = v.name + (v.gender.empty() ? "" : (" · " + v.gender));
                    addItem(m, v.id, lbl, cur == v.id);
                }
                AppendMenuW(m, MF_SEPARATOR, 0, nullptr);
            }
            addCatalog(openaiVoices());
        }
    }

    POINT pt; GetCursorPos(&pt);
    int pick = TrackPopupMenu(m, TPM_RETURNCMD | TPM_NONOTIFY, pt.x, pt.y, 0, hwnd, nullptr);
    DestroyMenu(m);
    if (pick >= 100 && size_t(pick - 100) < ids.size()) {
        g_draft.voice = ids[size_t(pick - 100)];
        InvalidateRect(hwnd, nullptr, FALSE);
    }
}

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

static int computeFlyoutHeightBase() {
    if (g_route == FlyoutRoute::Home) {
        int h = 52 + (g_notice.empty() ? 0 : 44);
        h += 22 + int(2 + g_cfg.profiles.size()) * 34 + 12;
        h += 54 + 24;
        h += 80;
        h += 76 + 14;
        return std::min(680, h);
    }
    if (g_route == FlyoutRoute::AddProviders) return 310;
    if (g_route == FlyoutRoute::Editor) {
        int rows = 5;
        if (g_draft.provider == Provider::OpenAI) rows = 6;
        else if (g_draft.provider == Provider::Volcengine) rows = (toLower(g_draft.model).find("2.0") != std::string::npos) ? 6 : 5;
        else if (g_draft.provider == Provider::MiniMax) rows = 6;
        else if (g_draft.provider == Provider::CLI) rows = 4;
        int extra = g_editorNotice.empty() ? 0 : 34;
        return 56 + rows * 38 + 18 + 46 + extra;
    }
    if (g_route == FlyoutRoute::Hotkey) return 528 + (g_hotkeyStatus.empty() ? 0 : 28);
    return 396;
}

static void positionAndShowFlyout(bool show) {
    if (!g_flyoutHwnd) return;
    if (!show) {
        commitInlineEdit();
        g_recordingTarget.store(0);
        ShowWindow(g_flyoutHwnd, SW_HIDE);
        KillTimer(g_flyoutHwnd, ID_TIMER_ANIM);
        return;
    }
    UINT dpi = currentDpi(g_flyoutHwnd);
    RECT wa{}; SystemParametersInfoW(SPI_GETWORKAREA, 0, &wa, 0);
    int w = S(kFlyWBase, dpi);
    int maxH = std::max(S(320, dpi), int(wa.bottom - wa.top) - S(24, dpi));
    int h = std::min(maxH, S(computeFlyoutHeightBase(), dpi));
    int x = wa.right - w - S(12, dpi);
    int y = wa.bottom - h - S(12, dpi);
    SetWindowPos(g_flyoutHwnd, HWND_TOPMOST, x, y, w, h, SWP_SHOWWINDOW);
    SetForegroundWindow(g_flyoutHwnd);
    if (g_route == FlyoutRoute::Home && g_cfg.speed >= 1.30) SetTimer(g_flyoutHwnd, ID_TIMER_ANIM, 25, nullptr);
    else KillTimer(g_flyoutHwnd, ID_TIMER_ANIM);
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
    UINT dpi = currentDpi(hwnd);
    auto d = [&](int px) { return S(px, dpi); };

    HDC mem = CreateCompatibleDC(hdc);
    HBITMAP bmp = CreateCompatibleBitmap(hdc, std::max(1, int(cr.right)), std::max(1, int(cr.bottom)));
    HGDIOBJ obmp = SelectObject(mem, bmp);

    // Studio Emerald Matte Obsidian Palette
    const COLORREF cBg      = RGB(11, 13, 12);
    const COLORREF cCard    = RGB(20, 24, 22);
    const COLORREF cField   = RGB(28, 34, 31);
    const COLORREF cBorder  = RGB(35, 43, 39);
    const COLORREF cText    = RGB(243, 245, 244);
    const COLORREF cMuted   = RGB(142, 152, 147);
    const COLORREF cAccent  = RGB(46, 184, 138);
    const COLORREF cOver    = RGB(255, 92, 97);

    HBRUSH bgBr = CreateSolidBrush(cBg);
    FillRect(mem, &cr, bgBr);
    DeleteObject(bgBr);

    HFONT fTitle = CreateFontW(-d(15), 0, 0, 0, FW_SEMIBOLD, 0, 0, 0, DEFAULT_CHARSET, 0, 0, CLEARTYPE_QUALITY, 0, L"Segoe UI");
    HFONT fBody  = CreateFontW(-d(13), 0, 0, 0, FW_NORMAL,   0, 0, 0, DEFAULT_CHARSET, 0, 0, CLEARTYPE_QUALITY, 0, L"Segoe UI");
    HFONT fBold  = CreateFontW(-d(13), 0, 0, 0, FW_SEMIBOLD, 0, 0, 0, DEFAULT_CHARSET, 0, 0, CLEARTYPE_QUALITY, 0, L"Segoe UI");
    HFONT fSmall = CreateFontW(-d(11), 0, 0, 0, FW_NORMAL,   0, 0, 0, DEFAULT_CHARSET, 0, 0, CLEARTYPE_QUALITY, 0, L"Segoe UI");

    g_zones.clear();
    const int flyW = cr.right;
    const int pad = d(14), cw = flyW - pad * 2;
    int y = d(12);

    if (g_route == FlyoutRoute::Home) {
        drawTextUtf8(mem, "VoxTap", {pad, y, pad + d(140), y + d(26)}, cText, DT_LEFT | DT_VCENTER, fTitle);
        RECT testRc = {flyW - pad - d(62), y, flyW - pad, y + d(26)};
        drawRoundedRect(mem, testRc, d(7), cField, cBorder);
        drawTextUtf8(mem, g_speech.isSpeaking() ? L("Stop", "停止") : L("Test", "试听"), testRc, cText, DT_CENTER | DT_VCENTER, fSmall);
        g_zones.push_back({testRc, []() {
            if (g_speech.isSpeaking()) g_speech.stop();
            else g_speech.speak(L("VoxTap is ready to use. Enjoy instant read-aloud!", "VoxTap 测试成功，现在可以开始使用了。"), g_cfg.activeProfile());
        }});
        y += d(38);

        if (!g_notice.empty()) {
            RECT nr = {pad, y, pad + cw, y + d(36)};
            drawRoundedRect(mem, nr, d(10), RGB(34, 28, 22), RGB(90, 66, 36));
            drawTextUtf8(mem, g_notice, {nr.left + d(10), nr.top, nr.right - d(10), nr.bottom}, RGB(245, 200, 120), DT_LEFT | DT_VCENTER, fSmall);
            y += d(44);
        }

        drawTextUtf8(mem, L("Voice Engines", "语音引擎"), {pad + d(4), y, pad + cw, y + d(18)}, cMuted, DT_LEFT | DT_VCENTER, fSmall);
        y += d(20);
        int rows = 2 + int(g_cfg.profiles.size());
        RECT vc = {pad, y, pad + cw, y + rows * d(34) + d(6)};
        drawRoundedRect(mem, vc, d(11), cCard, cBorder);
        int ry = y + d(3);

        // Row 0: Windows System Voice
        bool sysSel = (g_cfg.activeProfile() == nullptr);
        RECT r0 = {pad + d(4), ry, pad + cw - d(4), ry + d(34)};
        drawTextUtf8(mem, (sysSel ? "\xE2\x97\x89  " : "\xE2\x97\x8B  ") + L("Windows System Voice (Offline)", "Windows 系统语音（免费离线）"),
                     {r0.left + d(10), r0.top, r0.right - d(10), r0.bottom}, sysSel ? cAccent : cText, DT_LEFT | DT_VCENTER, fBody);
        g_zones.push_back({r0, [hwnd]() { g_cfg.selectedProfileId.clear(); saveConfig(); InvalidateRect(hwnd, nullptr, FALSE); }});
        ry += d(34);

        for (const auto& p : g_cfg.profiles) {
            bool sel = (g_cfg.activeProfile() && g_cfg.activeProfile()->id == p.id);
            RECT pr = {pad + d(4), ry, pad + cw - d(38), ry + d(34)};
            RECT gearR = {pad + cw - d(36), ry + d(3), pad + cw - d(6), ry + d(31)};
            drawTextUtf8(mem, (sel ? "\xE2\x97\x89  " : "\xE2\x97\x8B  ") + p.name,
                         {pr.left + d(10), pr.top, pr.right - d(4), pr.bottom}, sel ? cAccent : (p.isReady() ? cText : cMuted), DT_LEFT | DT_VCENTER, fBody);
            drawRoundedRect(mem, gearR, d(7), cField, cBorder);
            drawTextUtf8(mem, "\xE2\x9A\x99", gearR, cMuted, DT_CENTER | DT_VCENTER, fBody);
            std::string pid = p.id;
            VoiceProfile copyP = p;
            g_zones.push_back({pr, [hwnd, pid]() { g_cfg.selectedProfileId = pid; saveConfig(); InvalidateRect(hwnd, nullptr, FALSE); }});
            g_zones.push_back({gearR, [copyP]() { openEditorForProfile(copyP); }});
            ry += d(34);
        }

        RECT addR = {pad + d(4), ry, pad + cw - d(4), ry + d(34)};
        drawTextUtf8(mem, "+  " + L("Add Voice Engine", "添加语音引擎"),
                     {addR.left + d(10), addR.top, addR.right - d(24), addR.bottom}, cAccent, DT_LEFT | DT_VCENTER, fBody);
        drawTextUtf8(mem, "\xE2\x80\xBA", {addR.right - d(24), addR.top, addR.right - d(8), addR.bottom}, cMuted, DT_RIGHT | DT_VCENTER, fBody);
        g_zones.push_back({addR, []() { g_route = FlyoutRoute::AddProviders; positionAndShowFlyout(true); }});
        y = vc.bottom + d(10);

        // Trigger Key card
        RECT hc = {pad, y, pad + cw, y + d(42)};
        drawRoundedRect(mem, hc, d(11), cCard, cBorder);
        drawTextUtf8(mem, L("Trigger Key", "触发键"), {hc.left + d(12), hc.top, hc.left + d(110), hc.bottom}, cText, DT_LEFT | DT_VCENTER, fBold);
        drawTextUtf8(mem, hotkeyDisplay() + "  \xE2\x80\xBA", {hc.left + d(110), hc.top, hc.right - d(12), hc.bottom}, cMuted, DT_RIGHT | DT_VCENTER, fBody);
        g_zones.push_back({hc, []() { g_hotkeyStatus.clear(); g_recordingTarget.store(0); g_route = FlyoutRoute::Hotkey; positionAndShowFlyout(true); }});
        y = hc.bottom + d(6);

        drawTextUtf8(mem, L("Select text, then tap trigger key to read.", "用法：选中文字后轻点触发键朗读（再按停止）"),
                     {pad + d(4), y, pad + cw - d(4), y + d(16)}, cMuted, DT_LEFT | DT_VCENTER, fSmall);
        y += d(22);

        // Interactive Studio Emerald Speed Slider
        RECT sc = {pad, y, pad + cw, y + d(70)};
        drawRoundedRect(mem, sc, d(11), cCard, cBorder);
        bool isMax = (g_cfg.speed >= 1.999);
        drawTextUtf8(mem, L("Reading Speed", "朗读语速"), {sc.left + d(12), sc.top + d(8), sc.left + d(150), sc.top + d(28)}, cText, DT_LEFT | DT_VCENTER, fBold);
        drawTextUtf8(mem, formatSpeed(g_cfg.speed), {sc.right - d(90), sc.top + d(8), sc.right - d(12), sc.top + d(28)}, isMax ? cOver : cAccent, DT_RIGHT | DT_VCENTER, fBold);

        g_sliderRect = {sc.left + d(14), sc.top + d(38), sc.right - d(14), sc.top + d(56)};
        drawRoundedRect(mem, g_sliderRect, d(9), RGB(30, 36, 33), cBorder);
        double frac = std::max(0.0, std::min(1.0, g_cfg.speed - 1.0));
        int fillW = std::max(d(18), int(std::lround(frac * (g_sliderRect.right - g_sliderRect.left))));
        RECT fillR = {g_sliderRect.left, g_sliderRect.top, g_sliderRect.left + fillW, g_sliderRect.bottom};
        drawRoundedRect(mem, fillR, d(9), isMax ? cOver : cAccent, isMax ? cOver : cAccent);

        if (g_cfg.speed >= 1.30 && fillW > d(36)) {
            const char* glyphs[3] = {"\xE2\x99\xAA", "\xE2\x99\xAB", "\xE2\x99\xAC"};
            double spd = isMax ? 140.0 : (30.0 + (g_cfg.speed - 1.30) * 140.0);
            int span = std::max(d(24), fillW - d(20));
            for (int i = 0; i < 5; ++i) {
                int gx = g_sliderRect.left + d(6) + int(std::fmod(i * d(41) + g_animPhase * spd, double(span)));
                int gy = g_sliderRect.top + d(1) + int(std::sin(g_animPhase * 4.0 + i) * d(2));
                drawTextUtf8(mem, glyphs[i % 3], {gx, gy, gx + d(14), gy + d(16)}, RGB(255, 255, 255), DT_LEFT | DT_VCENTER, fSmall);
            }
        }
        int tx = g_sliderRect.left + int(std::lround(frac * (g_sliderRect.right - g_sliderRect.left - d(18)))) + d(9);
        int ty = (g_sliderRect.top + g_sliderRect.bottom) / 2;
        drawRoundedRect(mem, {tx - d(10), ty - d(10), tx + d(10), ty + d(10)}, d(10), RGB(255, 255, 255), RGB(20, 20, 20));
        y = sc.bottom + d(10);

        // Footer Card
        RECT fc = {pad, y, pad + cw, y + d(72)};
        drawRoundedRect(mem, fc, d(11), cCard, cBorder);
        RECT moreR = {fc.left + d(4), fc.top + d(2), fc.right - d(4), fc.top + d(36)};
        drawTextUtf8(mem, L("More Settings", "更多设置"), {moreR.left + d(10), moreR.top, moreR.right - d(24), moreR.bottom}, cText, DT_LEFT | DT_VCENTER, fBody);
        drawTextUtf8(mem, "\xE2\x80\xBA", {moreR.right - d(24), moreR.top, moreR.right - d(8), moreR.bottom}, cMuted, DT_RIGHT | DT_VCENTER, fBody);
        g_zones.push_back({moreR, []() { g_route = FlyoutRoute::More; positionAndShowFlyout(true); }});

        RECT quitR = {fc.left + d(4), fc.top + d(36), fc.right - d(4), fc.top + d(70)};
        drawTextUtf8(mem, L("Quit VoxTap", "退出 VoxTap"), {quitR.left + d(10), quitR.top, quitR.right - d(10), quitR.bottom}, cText, DT_LEFT | DT_VCENTER, fBody);
        g_zones.push_back({quitR, []() { PostQuitMessage(0); }});

    } else if (g_route == FlyoutRoute::AddProviders) {
        RECT backR = {pad, y, pad + d(76), y + d(26)};
        drawTextUtf8(mem, L("\xE2\x80\xB9 Back", "\xE2\x80\xB9 返回"), backR, cAccent, DT_LEFT | DT_VCENTER, fBody);
        drawTextUtf8(mem, L("Add Voice Engine", "添加语音引擎"), {pad + d(76), y, flyW - pad - d(76), y + d(26)}, cText, DT_CENTER | DT_VCENTER, fBold);
        g_zones.push_back({backR, []() { g_route = FlyoutRoute::Home; positionAndShowFlyout(true); }});
        y += d(38);

        struct ProvItem { Provider p; std::string title; std::string sub; };
        std::vector<ProvItem> items = {
            {Provider::XAI,        "Grok (xAI) TTS", "5 Voices \xC2\xB7 /v1/tts"},
            {Provider::Gemini,     "Google Gemini 3.8 TTS", "30 Voices \xC2\xB7 Free Tier"},
            {Provider::Volcengine, L("Volcengine Doubao 3.0 / 2.0", "火山引擎 · 豆包 3.0 / 2.0"), "Seed-TTS Streaming"},
            {Provider::OpenAI,     L("OpenAI / SiliconFlow / Local", "OpenAI / 硅基流动 / 本地"), "/v1/audio/speech"},
            {Provider::MiniMax,    L("MiniMax / Hailuo Speech", "海螺语音 · MiniMax"), "speech-2.8-hd"},
            {Provider::CLI,        L("Custom Local Command Pipe", "自定义本地命令管道"), "stdin UTF-8 \xE2\x86\x92 PCM"},
        };
        RECT card = {pad, y, pad + cw, y + int(items.size()) * d(40) + d(8)};
        drawRoundedRect(mem, card, d(11), cCard, cBorder);
        int ry = y + d(4);
        for (const auto& it : items) {
            RECT r = {pad + d(4), ry, pad + cw - d(4), ry + d(40)};
            drawTextUtf8(mem, it.title, {r.left + d(12), r.top + d(3), r.right - d(24), r.top + d(21)}, cText, DT_LEFT | DT_VCENTER, fBold);
            drawTextUtf8(mem, it.sub,   {r.left + d(12), r.top + d(21), r.right - d(24), r.bottom - d(2)}, cMuted, DT_LEFT | DT_VCENTER, fSmall);
            drawTextUtf8(mem, "\xE2\x80\xBA", {r.right - d(22), r.top, r.right - d(8), r.bottom}, cMuted, DT_RIGHT | DT_VCENTER, fBody);
            Provider pv = it.p;
            g_zones.push_back({r, [pv]() { openEditorForNew(pv); }});
            ry += d(40);
        }

    } else if (g_route == FlyoutRoute::Editor) {
        RECT backR = {pad, y, pad + d(72), y + d(26)};
        drawTextUtf8(mem, L("\xE2\x80\xB9 Back", "\xE2\x80\xB9 返回"), backR, cAccent, DT_LEFT | DT_VCENTER, fBody);
        drawTextUtf8(mem, g_draftIsNew ? L("Add Voice Engine", "添加语音引擎") : L("Edit Engine", "编辑引擎"),
                     {pad + d(72), y, flyW - pad - d(72), y + d(26)}, cText, DT_CENTER | DT_VCENTER, fBold);
        RECT saveR = {flyW - pad - d(62), y, flyW - pad, y + d(26)};
        drawRoundedRect(mem, saveR, d(7), cAccent, cAccent);
        drawTextUtf8(mem, L("Save", "保存"), saveR, RGB(11, 13, 12), DT_CENTER | DT_VCENTER, fBold);
        g_zones.push_back({backR, []() { commitInlineEdit(); g_route = FlyoutRoute::Home; positionAndShowFlyout(true); }});
        g_zones.push_back({saveR, [hwnd]() {
            commitInlineEdit();
            if (trim(g_draft.name).empty()) {
                bool isZh = (resolvedLang() == AppLang::Zh || resolvedLang() == AppLang::ZhHant);
                g_draft.name = g_cfg.nextDefaultName(g_draft.provider, toLower(g_draft.model).find("2.0") != std::string::npos, isZh);
            }
            if (!g_draft.isReady()) {
                g_editorNotice = L("Please fill required Key / URL / Command first.", "请先填写必填的密钥 / 地址 / 命令");
                positionAndShowFlyout(true);
                return;
            }
            if (g_draftIsNew) {
                g_cfg.profiles.push_back(g_draft);
            } else {
                bool replaced = false;
                for (auto& p : g_cfg.profiles) {
                    if (p.id == g_draft.id) { p = g_draft; replaced = true; break; }
                }
                if (!replaced) g_cfg.profiles.push_back(g_draft);
            }
            g_cfg.selectedProfileId = g_draft.id;
            saveConfig();
            g_route = FlyoutRoute::Home;
            positionAndShowFlyout(true);
            InvalidateRect(hwnd, nullptr, FALSE);
        }});
        y += d(38);

        if (!g_editorNotice.empty()) {
            RECT nr = {pad, y, pad + cw, y + d(28)};
            drawRoundedRect(mem, nr, d(8), RGB(34, 28, 22), RGB(90, 66, 36));
            drawTextUtf8(mem, g_editorNotice, {nr.left + d(8), nr.top, nr.right - d(8), nr.bottom}, RGB(245, 200, 120), DT_LEFT | DT_VCENTER, fSmall);
            y += d(34);
        }

        // Collect editor rows dynamically by provider
        struct EdRow {
            std::string label;
            std::string value;
            std::string editField; // non-empty => click to inline edit
            std::string actionBtn; // optional right mini-button text
            std::function<void()> onRowClick;
            std::function<void()> onBtnClick;
        };
        std::vector<EdRow> rows;

        rows.push_back({L("Name", "名称"), g_draft.name, "name", "", nullptr, nullptr});

        if (g_draft.provider == Provider::OpenAI) {
            std::string st; { std::lock_guard<std::mutex> lk(g_asyncMu); st = g_oaiProbeStatus; }
            rows.push_back({L("Endpoint URL", "接口地址"), g_draft.url, "url", L("Preset\xE2\x96\xBE", "预设\xE2\x96\xBE"), nullptr, [hwnd]() {
                commitInlineEdit(); SuppressHideGuard g;
                HMENU m = CreatePopupMenu();
                AppendMenuW(m, MF_STRING, 1, L"OpenAI (api.openai.com)");
                AppendMenuW(m, MF_STRING, 2, L"SiliconFlow (api.siliconflow.cn)");
                AppendMenuW(m, MF_STRING, 3, L"Local Kokoro (127.0.0.1:8880)");
                POINT pt; GetCursorPos(&pt);
                int pick = TrackPopupMenu(m, TPM_RETURNCMD | TPM_NONOTIFY, pt.x, pt.y, 0, hwnd, nullptr);
                DestroyMenu(m);
                if (pick == 1) { g_draft.url = "https://api.openai.com/v1/audio/speech"; g_draft.model = "gpt-4o-mini-tts"; g_draft.voice = "coral"; }
                else if (pick == 2) { g_draft.url = "https://api.siliconflow.cn/v1/audio/speech"; g_draft.model = "FunAudioLLM/CosyVoice2-0.5B"; g_draft.voice = "FunAudioLLM/CosyVoice2-0.5B:alex"; }
                else if (pick == 3) { g_draft.url = "http://127.0.0.1:8880/v1/audio/speech"; g_draft.model = "kokoro"; g_draft.voice = "zf_xiaobei"; }
                if (pick > 0) InvalidateRect(hwnd, nullptr, FALSE);
            }});
            rows.push_back({L("API Key", "API 密钥"), maskSecret(g_draft.apiKey), "apiKey", "", nullptr, nullptr});
            rows.push_back({L("Model", "模型"), g_draft.model, "model", L("\xE2\x86\xBB Probe", "\xE2\x86\xBB 探测"), nullptr, []() { commitInlineEdit(); triggerOpenAIProbe(); }});
            rows.push_back({L("Voice", "音色"), voiceDisplayLabel(g_draft) + (st.empty() ? "" : (" [" + st + "]")), "", "\xE2\x96\xBE", [hwnd]() { showVoicePickerMenu(hwnd); }, [hwnd]() { showVoicePickerMenu(hwnd); }});
            rows.push_back({L("Voice ID", "音色 ID"), g_draft.voice, "voice", "", nullptr, nullptr});

        } else if (g_draft.provider == Provider::XAI) {
            rows.push_back({L("API Key", "API 密钥"), maskSecret(g_draft.apiKey), "apiKey", "", nullptr, nullptr});
            rows.push_back({L("Language", "语言"), trim(g_draft.model).empty() ? "auto" : g_draft.model, "", "\xE2\x96\xBE", [hwnd]() {
                commitInlineEdit(); SuppressHideGuard g;
                const char* langs[] = {"auto", "zh", "en", "ja", "ko", "es", "fr", "de", "pt", "ru"};
                HMENU m = CreatePopupMenu();
                for (int i = 0; i < 10; ++i) AppendMenuW(m, MF_STRING | (g_draft.model == langs[i] ? MF_CHECKED : 0), i + 1, utf8ToWide(langs[i]).c_str());
                POINT pt; GetCursorPos(&pt);
                int pick = TrackPopupMenu(m, TPM_RETURNCMD | TPM_NONOTIFY, pt.x, pt.y, 0, hwnd, nullptr);
                DestroyMenu(m);
                if (pick >= 1 && pick <= 10) { g_draft.model = langs[pick - 1]; InvalidateRect(hwnd, nullptr, FALSE); }
            }, nullptr});
            rows.push_back({L("Voice", "音色"), voiceDisplayLabel(g_draft), "", "\xE2\x96\xBE", [hwnd]() { showVoicePickerMenu(hwnd); }, nullptr});
            rows.push_back({L("Voice ID", "音色 ID"), g_draft.voice, "voice", "", nullptr, nullptr});

        } else if (g_draft.provider == Provider::Volcengine) {
            bool isV2 = (toLower(g_draft.model).find("2.0") != std::string::npos);
            rows.push_back({L("Model", "版本"), isV2 ? "Doubao 2.0 (seed-tts-2.0)" : "Doubao 3.0 (doubao-seed-tts-3.0)", "", "\xE2\x96\xBE", [hwnd]() {
                commitInlineEdit(); SuppressHideGuard g;
                HMENU m = CreatePopupMenu();
                bool v2 = (toLower(g_draft.model).find("2.0") != std::string::npos);
                AppendMenuW(m, MF_STRING | (!v2 ? MF_CHECKED : 0), 1, L"Doubao 3.0 (doubao-seed-tts-3.0)");
                AppendMenuW(m, MF_STRING | (v2 ? MF_CHECKED : 0), 2, L"Doubao 2.0 (seed-tts-2.0)");
                POINT pt; GetCursorPos(&pt);
                int pick = TrackPopupMenu(m, TPM_RETURNCMD | TPM_NONOTIFY, pt.x, pt.y, 0, hwnd, nullptr);
                DestroyMenu(m);
                if (pick == 1) { g_draft.model = "doubao-seed-tts-3.0"; g_draft.voice = "multi_female_xiaohe_taiwan_v3_uranus_bigtts"; positionAndShowFlyout(true); }
                else if (pick == 2) { g_draft.model = "seed-tts-2.0"; g_draft.voice = "zh_female_tianmeitaozi_uranus_bigtts"; positionAndShowFlyout(true); }
            }, nullptr});
            rows.push_back({L("API Key", "API 密钥"), maskSecret(g_draft.apiKey), "apiKey", "", nullptr, nullptr});
            if (isV2) {
                rows.push_back({"App ID", g_draft.appId.empty() ? L("Optional", "可选（单 Key 可留空）") : g_draft.appId, "appId", "", nullptr, nullptr});
            }
            rows.push_back({L("Voice", "音色"), voiceDisplayLabel(g_draft), "", "\xE2\x96\xBE", [hwnd]() { showVoicePickerMenu(hwnd); }, nullptr});
            rows.push_back({L("Voice ID", "音色 ID"), g_draft.voice, "voice", "", nullptr, nullptr});

        } else if (g_draft.provider == Provider::MiniMax) {
            bool isGlobal = (toLower(g_draft.url).find("minimax.io") != std::string::npos);
            rows.push_back({L("Endpoint URL", "节点"), isGlobal ? "Global (api.minimax.io)" : "China (api.minimaxi.com)", "", "\xE2\x96\xBE", [hwnd]() {
                commitInlineEdit(); SuppressHideGuard g;
                HMENU m = CreatePopupMenu();
                bool gl = (toLower(g_draft.url).find("minimax.io") != std::string::npos);
                AppendMenuW(m, MF_STRING | (!gl ? MF_CHECKED : 0), 1, L"China (api.minimaxi.com)");
                AppendMenuW(m, MF_STRING | (gl ? MF_CHECKED : 0), 2, L"Global (api.minimax.io)");
                POINT pt; GetCursorPos(&pt);
                int pick = TrackPopupMenu(m, TPM_RETURNCMD | TPM_NONOTIFY, pt.x, pt.y, 0, hwnd, nullptr);
                DestroyMenu(m);
                if (pick == 1) { g_draft.url = "https://api.minimaxi.com/v1/t2a_v2"; InvalidateRect(hwnd, nullptr, FALSE); }
                else if (pick == 2) { g_draft.url = "https://api.minimax.io/v1/t2a_v2"; InvalidateRect(hwnd, nullptr, FALSE); }
            }, nullptr});
            rows.push_back({L("API Key", "API 密钥"), maskSecret(g_draft.apiKey), "apiKey", "", nullptr, nullptr});
            rows.push_back({L("Model", "模型"), g_draft.model, "", "\xE2\x96\xBE", [hwnd]() {
                commitInlineEdit(); SuppressHideGuard g;
                const char* ms[] = {"speech-2.8-hd", "speech-2.8-turbo", "speech-02-hd", "speech-02-turbo"};
                HMENU m = CreatePopupMenu();
                for (int i = 0; i < 4; ++i) AppendMenuW(m, MF_STRING | (g_draft.model == ms[i] ? MF_CHECKED : 0), i + 1, utf8ToWide(ms[i]).c_str());
                POINT pt; GetCursorPos(&pt);
                int pick = TrackPopupMenu(m, TPM_RETURNCMD | TPM_NONOTIFY, pt.x, pt.y, 0, hwnd, nullptr);
                DestroyMenu(m);
                if (pick >= 1 && pick <= 4) { g_draft.model = ms[pick - 1]; InvalidateRect(hwnd, nullptr, FALSE); }
            }, nullptr});
            rows.push_back({L("Voice", "音色"), voiceDisplayLabel(g_draft), "", "\xE2\x96\xBE", [hwnd]() { showVoicePickerMenu(hwnd); }, nullptr});
            rows.push_back({L("Voice ID", "音色 ID"), g_draft.voice, "voice", "", nullptr, nullptr});

        } else if (g_draft.provider == Provider::Gemini) {
            rows.push_back({L("API Key", "API 密钥"), maskSecret(g_draft.apiKey), "apiKey", "", nullptr, nullptr});
            rows.push_back({L("Model", "模型"), g_draft.model, "", "\xE2\x96\xBE", [hwnd]() {
                commitInlineEdit(); SuppressHideGuard g;
                const char* ms[] = {"gemini-3.8-flash-lite-tts", "gemini-3.8-flash-tts", "gemini-3.1-flash-tts-preview"};
                HMENU m = CreatePopupMenu();
                for (int i = 0; i < 3; ++i) AppendMenuW(m, MF_STRING | (g_draft.model == ms[i] ? MF_CHECKED : 0), i + 1, utf8ToWide(ms[i]).c_str());
                POINT pt; GetCursorPos(&pt);
                int pick = TrackPopupMenu(m, TPM_RETURNCMD | TPM_NONOTIFY, pt.x, pt.y, 0, hwnd, nullptr);
                DestroyMenu(m);
                if (pick >= 1 && pick <= 3) { g_draft.model = ms[pick - 1]; InvalidateRect(hwnd, nullptr, FALSE); }
            }, nullptr});
            rows.push_back({L("Voice", "音色"), voiceDisplayLabel(g_draft), "", "\xE2\x96\xBE", [hwnd]() { showVoicePickerMenu(hwnd); }, nullptr});
            rows.push_back({L("Voice ID", "音色 ID"), g_draft.voice, "voice", "", nullptr, nullptr});

        } else if (g_draft.provider == Provider::CLI) {
            std::string cliSt;
            { std::lock_guard<std::mutex> lk(g_asyncMu); cliSt = g_cliProbeStatus; }
            rows.push_back({L("Command", "命令"), g_draft.command.empty() ? L("Click to enter command…", "点击输入本地命令路径…") : g_draft.command, "command", "", nullptr, nullptr});
            rows.push_back({L("Voice", "音色"), voiceDisplayLabel(g_draft) + (cliSt.empty() ? "" : (" (" + cliSt + ")")), "", L("\xE2\x86\xBB Sync Voices", "\xE2\x86\xBB 同步音色"),
                            [hwnd]() { showVoicePickerMenu(hwnd); },
                            []() { commitInlineEdit(); triggerCliVoiceProbe(true); }});
            rows.push_back({L("Voice ID", "音色 ID"), g_draft.effectiveCLIVoice().empty() ? L("Optional (VOXTAP_VOICE)", "可选（透传 VOXTAP_VOICE）") : g_draft.effectiveCLIVoice(), "voice", "", nullptr, nullptr});
        }

        RECT card = {pad, y, pad + cw, y + int(rows.size()) * d(38) + d(8)};
        drawRoundedRect(mem, card, d(11), cCard, cBorder);
        int ry = y + d(4);
        const int labelW = d(86);
        for (const auto& row : rows) {
            RECT r = {pad + d(4), ry, pad + cw - d(4), ry + d(38)};
            drawTextUtf8(mem, row.label, {r.left + d(10), r.top, r.left + labelW, r.bottom}, cMuted, DT_LEFT | DT_VCENTER, fSmall);
            int rightLimit = r.right - d(8);
            if (!row.actionBtn.empty() && row.onBtnClick) {
                int bw = (row.actionBtn.size() > 4) ? d(78) : d(26);
                RECT btnR = {r.right - bw - d(6), r.top + d(6), r.right - d(6), r.bottom - d(6)};
                drawRoundedRect(mem, btnR, d(6), cField, cBorder);
                drawTextUtf8(mem, row.actionBtn, btnR, cAccent, DT_CENTER | DT_VCENTER, fSmall);
                g_zones.push_back({btnR, row.onBtnClick});
                rightLimit = btnR.left - d(6);
            }
            RECT valR = {r.left + labelW + d(2), r.top + d(4), rightLimit, r.bottom - d(4)};
            bool isEditing = (!row.editField.empty() && g_activeEditField == row.editField);
            if (!isEditing) {
                if (!row.editField.empty()) drawRoundedRect(mem, valR, d(6), cField, cBorder);
                std::string disp = row.value.empty() ? L("Click to edit…", "点击输入…") : row.value;
                COLORREF vc = row.value.empty() ? cMuted : (!row.editField.empty() ? cText : cAccent);
                drawTextUtf8(mem, disp, {valR.left + d(8), valR.top, valR.right - d(6), valR.bottom}, vc, DT_LEFT | DT_VCENTER, fBody);
            }
            if (!row.editField.empty()) {
                std::string ef = row.editField;
                g_zones.push_back({valR, [ef, valR, dpi]() { beginInlineEdit(ef, valR, dpi); }});
            } else if (row.onRowClick) {
                g_zones.push_back({valR, row.onRowClick});
            }
            ry += d(38);
        }
        y = card.bottom + d(12);

        // Bottom editor actions: Test, Get Key, Delete
        int btnH = d(32);
        int bx = pad;
        RECT testBtn = {bx, y, bx + d(76), y + btnH};
        drawRoundedRect(mem, testBtn, d(8), cField, cBorder);
        drawTextUtf8(mem, g_speech.isSpeaking() ? L("Stop", "停止") : L("Test", "试听"), testBtn, cText, DT_CENTER | DT_VCENTER, fSmall);
        g_zones.push_back({testBtn, []() {
            commitInlineEdit();
            if (g_speech.isSpeaking()) { g_speech.stop(); return; }
            if (!g_draft.isReady()) {
                g_editorNotice = L("Fill required fields before testing.", "请先填写必填项再试听");
                positionAndShowFlyout(true);
                return;
            }
            g_editorNotice.clear();
            g_speech.speak(L("VoxTap voice test succeeded!", "VoxTap 音色试听测试成功。"), &g_draft);
        }});
        bx = testBtn.right + d(8);

        std::string keyUrl = providerKeyUrl(g_draft.provider);
        if (!keyUrl.empty()) {
            RECT keyBtn = {bx, y, bx + d(96), y + btnH};
            drawRoundedRect(mem, keyBtn, d(8), cField, cBorder);
            drawTextUtf8(mem, L("Get Key\xE2\x86\x97", "获取 Key\xE2\x86\x97"), keyBtn, cAccent, DT_CENTER | DT_VCENTER, fSmall);
            g_zones.push_back({keyBtn, [keyUrl]() { ShellExecuteW(nullptr, L"open", utf8ToWide(keyUrl).c_str(), nullptr, nullptr, SW_SHOWNORMAL); }});
        }

        if (!g_draftIsNew) {
            RECT delBtn = {pad + cw - d(76), y, pad + cw, y + btnH};
            drawRoundedRect(mem, delBtn, d(8), RGB(44, 22, 24), RGB(110, 42, 46));
            drawTextUtf8(mem, L("Delete", "删除"), delBtn, cOver, DT_CENTER | DT_VCENTER, fSmall);
            g_zones.push_back({delBtn, []() {
                cancelInlineEdit();
                std::string delId = g_draft.id;
                g_cfg.profiles.erase(
                    std::remove_if(g_cfg.profiles.begin(), g_cfg.profiles.end(), [&](const VoiceProfile& vp) { return vp.id == delId; }),
                    g_cfg.profiles.end());
                if (g_cfg.selectedProfileId == delId) g_cfg.selectedProfileId.clear();
                saveConfig();
                g_route = FlyoutRoute::Home;
                positionAndShowFlyout(true);
            }});
        }

    } else if (g_route == FlyoutRoute::Hotkey) {
        RECT backR = {pad, y, pad + d(72), y + d(26)};
        drawTextUtf8(mem, L("\xE2\x80\xB9 Back", "\xE2\x80\xB9 返回"), backR, cAccent, DT_LEFT | DT_VCENTER, fBody);
        drawTextUtf8(mem, L("Trigger Key", "触发键设置"), {pad + d(72), y, flyW - pad - d(72), y + d(26)}, cText, DT_CENTER | DT_VCENTER, fBold);
        g_zones.push_back({backR, []() { g_recordingTarget.store(0); g_route = FlyoutRoute::Home; positionAndShowFlyout(true); }});
        y += d(38);

        // Unified Shortcut Recorder box (F1-F20 or multi-key combo)
        bool recMain = (g_recordingTarget.load() == 1);
        RECT recR = {pad, y, pad + cw - (g_cfg.hasCustomCombo ? d(34) : 0), y + d(36)};
        drawRoundedRect(mem, recR, d(10), recMain ? RGB(20, 42, 34) : cCard, recMain ? cAccent : cBorder);
        std::string recLabel;
        if (recMain) {
            recLabel = L("Listening\xE2\x80\xA6 press key or combo (Esc to cancel)", "正在监听…请按单键或组合键（Esc 取消）");
        } else if (g_cfg.hotkeyMode == "combo" && g_cfg.hotkeyCombo.valid()) {
            recLabel = L("Custom: ", "自定义：") + formatKeyCombo(g_cfg.hotkeyCombo);
        } else {
            recLabel = L("Click & press single key or shortcut\xE2\x80\xA6", "点击此处按下单键或组合快捷键…");
        }
        drawTextUtf8(mem, recLabel, {recR.left + d(12), recR.top, recR.right - d(10), recR.bottom},
                     (recMain || g_cfg.hotkeyMode == "combo") ? cAccent : cMuted, DT_LEFT | DT_VCENTER, fSmall);
        g_zones.push_back({recR, [hwnd]() {
            g_hotkeyStatus.clear();
            g_recordingTarget.store(g_recordingTarget.load() == 1 ? 0 : 1);
            SetFocus(hwnd);
            InvalidateRect(hwnd, nullptr, FALSE);
        }});
        if (g_cfg.hasCustomCombo) {
            RECT clrR = {recR.right + d(6), y, pad + cw, y + d(36)};
            drawRoundedRect(mem, clrR, d(10), cCard, cBorder);
            drawTextUtf8(mem, "\xC3\x97", clrR, cMuted, DT_CENTER | DT_VCENTER, fBold);
            g_zones.push_back({clrR, [hwnd]() {
                g_cfg.hasCustomCombo = false;
                g_cfg.hotkeyMode = "singleTap";
                g_recordingTarget.store(0);
                saveConfig(); syncHotkeys();
                InvalidateRect(hwnd, nullptr, FALSE);
            }});
        }
        y += d(44);

        if (!g_hotkeyStatus.empty()) {
            drawTextUtf8(mem, g_hotkeyStatus, {pad + d(4), y, pad + cw - d(4), y + d(20)}, RGB(245, 200, 120), DT_LEFT | DT_VCENTER, fSmall);
            y += d(26);
        }

        // Single-tap modifier card
        RECT mc = {pad, y, pad + cw, y + 4 * d(34) + d(8)};
        drawRoundedRect(mem, mc, d(11), cCard, cBorder);
        const char* mods[4] = {"control", "alt", "shift", "win"};
        const char* titles[4] = {"Control", "Alt", "Shift", "Win"};
        for (int i = 0; i < 4; ++i) {
            RECT r = {pad + d(4), y + d(4) + i * d(34), pad + cw - d(4), y + d(4) + (i + 1) * d(34)};
            bool active = (g_cfg.hotkeyMode == "singleTap" && g_cfg.hotkeyMod == mods[i]);
            drawTextUtf8(mem, titles[i], {r.left + d(12), r.top, r.right - d(36), r.bottom}, cText, DT_LEFT | DT_VCENTER, fBody);
            if (active) drawTextUtf8(mem, "\xE2\x9C\x93", {r.right - d(32), r.top, r.right - d(10), r.bottom}, cAccent, DT_RIGHT | DT_VCENTER, fBold);
            std::string mk = mods[i];
            g_zones.push_back({r, [hwnd, mk]() {
                g_recordingTarget.store(0);
                g_cfg.hotkeyMode = "singleTap"; g_cfg.hotkeyMod = mk; saveConfig(); syncHotkeys(); InvalidateRect(hwnd, nullptr, FALSE);
            }});
        }
        y = mc.bottom + d(10);

        // Key side card
        RECT sc = {pad, y, pad + cw, y + 3 * d(32) + d(8)};
        drawRoundedRect(mem, sc, d(11), cCard, cBorder);
        const char* sides[3] = {"both", "left", "right"};
        std::string stitles[3] = {L("Either Side", "左右均可"), L("Left Only", "仅左键"), L("Right Only", "仅右键")};
        for (int i = 0; i < 3; ++i) {
            RECT r = {pad + d(4), y + d(4) + i * d(32), pad + cw - d(4), y + d(4) + (i + 1) * d(32)};
            bool active = (g_cfg.hotkeySide == sides[i]);
            drawTextUtf8(mem, stitles[i], {r.left + d(12), r.top, r.right - d(36), r.bottom}, cText, DT_LEFT | DT_VCENTER, fBody);
            if (active) drawTextUtf8(mem, "\xE2\x9C\x93", {r.right - d(32), r.top, r.right - d(10), r.bottom}, cAccent, DT_RIGHT | DT_VCENTER, fBold);
            std::string sk = sides[i];
            g_zones.push_back({r, [hwnd, sk]() { g_cfg.hotkeySide = sk; saveConfig(); InvalidateRect(hwnd, nullptr, FALSE); }});
        }
        y = sc.bottom + d(10);

        // Fresh Copy Relay + Dedicated Clipboard Shortcut
        RECT clipCard = {pad, y, pad + cw, y + d(76)};
        drawRoundedRect(mem, clipCard, d(11), cCard, cBorder);
        RECT relayR = {clipCard.left + d(4), clipCard.top + d(2), clipCard.right - d(4), clipCard.top + d(38)};
        drawTextUtf8(mem, L("Fresh copy relay (Ctrl+C \xE2\x86\x92 tap in 8s)", "复制后 8 秒内按键直接朗读"),
                     {relayR.left + d(10), relayR.top, relayR.right - d(46), relayR.bottom}, cText, DT_LEFT | DT_VCENTER, fSmall);
        drawTextUtf8(mem, g_cfg.recentCopyFallback ? "ON" : "OFF",
                     {relayR.right - d(42), relayR.top, relayR.right - d(10), relayR.bottom}, g_cfg.recentCopyFallback ? cAccent : cMuted, DT_RIGHT | DT_VCENTER, fBold);
        g_zones.push_back({relayR, [hwnd]() { g_cfg.recentCopyFallback = !g_cfg.recentCopyFallback; saveConfig(); InvalidateRect(hwnd, nullptr, FALSE); }});

        bool recClip = (g_recordingTarget.load() == 2);
        bool hasClip = g_cfg.clipboardCombo.valid();
        RECT ckR = {clipCard.left + d(4), clipCard.top + d(38), clipCard.right - (hasClip ? d(34) : d(4)), clipCard.bottom - d(2)};
        drawTextUtf8(mem, L("Clipboard Key", "剪贴簿快捷键"), {ckR.left + d(10), ckR.top, ckR.left + d(116), ckR.bottom}, cText, DT_LEFT | DT_VCENTER, fSmall);
        std::string ckVal = recClip ? L("Press shortcut…", "请按快捷键…") : (hasClip ? formatKeyCombo(g_cfg.clipboardCombo) : L("Not Set", "未设置"));
        drawTextUtf8(mem, ckVal, {ckR.left + d(116), ckR.top, ckR.right - d(10), ckR.bottom}, (recClip || hasClip) ? cAccent : cMuted, DT_RIGHT | DT_VCENTER, fSmall);
        g_zones.push_back({ckR, [hwnd]() {
            g_hotkeyStatus.clear();
            g_recordingTarget.store(g_recordingTarget.load() == 2 ? 0 : 2);
            SetFocus(hwnd);
            InvalidateRect(hwnd, nullptr, FALSE);
        }});
        if (hasClip) {
            RECT clrC = {ckR.right + d(2), clipCard.top + d(42), clipCard.right - d(6), clipCard.bottom - d(6)};
            drawRoundedRect(mem, clrC, d(6), cField, cBorder);
            drawTextUtf8(mem, "\xC3\x97", clrC, cMuted, DT_CENTER | DT_VCENTER, fSmall);
            g_zones.push_back({clrC, [hwnd]() {
                g_cfg.clipboardCombo = {0, 0};
                g_recordingTarget.store(0);
                saveConfig(); syncHotkeys();
                InvalidateRect(hwnd, nullptr, FALSE);
            }});
        }

    } else {
        // More Settings
        RECT backR = {pad, y, pad + d(72), y + d(26)};
        drawTextUtf8(mem, L("\xE2\x80\xB9 Back", "\xE2\x80\xB9 返回"), backR, cAccent, DT_LEFT | DT_VCENTER, fBody);
        drawTextUtf8(mem, L("More Settings", "更多设置"), {pad + d(72), y, flyW - pad - d(72), y + d(26)}, cText, DT_CENTER | DT_VCENTER, fBold);
        g_zones.push_back({backR, []() { g_route = FlyoutRoute::Home; positionAndShowFlyout(true); }});
        y += d(38);

        RECT card = {pad, y, pad + cw, y + 5 * d(36) + d(8)};
        drawRoundedRect(mem, card, d(11), cCard, cBorder);
        auto addToggle = [&](int idx, const std::string& label, bool on, std::function<void()> fn) {
            RECT r = {pad + d(4), y + d(4) + idx * d(36), pad + cw - d(4), y + d(4) + (idx + 1) * d(36)};
            drawTextUtf8(mem, label, {r.left + d(12), r.top, r.right - d(56), r.bottom}, cText, DT_LEFT | DT_VCENTER, fBody);
            drawTextUtf8(mem, on ? "ON" : "OFF", {r.right - d(50), r.top, r.right - d(12), r.bottom}, on ? cAccent : cMuted, DT_RIGHT | DT_VCENTER, fBold);
            g_zones.push_back({r, fn});
        };
        addToggle(0, L("Read text in brackets (skip [1])", "朗读括号内文字（跳 [1]）"), g_cfg.readBrackets, [hwnd]() { g_cfg.readBrackets = !g_cfg.readBrackets; saveConfig(); InvalidateRect(hwnd, nullptr, FALSE); });
        addToggle(1, L("Skip URLs automatically", "自动跳过网址链接"), g_cfg.skipURLs, [hwnd]() { g_cfg.skipURLs = !g_cfg.skipURLs; saveConfig(); InvalidateRect(hwnd, nullptr, FALSE); });
        addToggle(2, L("Launch at Startup", "开机自动启动"), isAutoStartEnabled(), [hwnd]() { setAutoStart(!isAutoStartEnabled()); InvalidateRect(hwnd, nullptr, FALSE); });

        RECT langR = {pad + d(4), y + d(4) + 3 * d(36), pad + cw - d(4), y + d(4) + 4 * d(36)};
        std::string curLangName = "Follow System";
        for (const auto& lm : allLanguages()) if (lm.lang == g_cfg.language) curLangName = (lm.lang == AppLang::System ? L("Follow System", "跟随系统") : lm.menuLabel);
        drawTextUtf8(mem, L("Language", "语言"), {langR.left + d(12), langR.top, langR.left + d(100), langR.bottom}, cText, DT_LEFT | DT_VCENTER, fBody);
        drawTextUtf8(mem, curLangName + "  \xE2\x96\xBE", {langR.left + d(100), langR.top, langR.right - d(12), langR.bottom}, cAccent, DT_RIGHT | DT_VCENTER, fBody);
        g_zones.push_back({langR, [hwnd]() {
            SuppressHideGuard g;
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

        RECT logR = {pad + d(4), y + d(4) + 4 * d(36), pad + cw - d(4), y + d(4) + 5 * d(36)};
        drawTextUtf8(mem, L("Open Config / Log Folder", "打开配置与日志目录"), {logR.left + d(12), logR.top, logR.right - d(12), logR.bottom}, cText, DT_LEFT | DT_VCENTER, fBody);
        g_zones.push_back({logR, []() { ShellExecuteW(nullptr, L"open", g_appDir.c_str(), nullptr, nullptr, SW_SHOWNORMAL); }});
        y = card.bottom + d(12);

        RECT ab = {pad, y, pad + cw, y + d(82)};
        drawRoundedRect(mem, ab, d(11), cCard, cBorder);
        drawTextUtf8(mem, std::string("VoxTap v") + kAppVersion, {ab.left + d(12), ab.top + d(6), ab.right - d(12), ab.top + d(36)}, cText, DT_LEFT | DT_VCENTER, fBold);

        UpdateState us; std::string latest;
        { std::lock_guard<std::mutex> lk(g_asyncMu); us = g_updateState; latest = g_latestVersionTag; }
        std::string updText = L("Check Update", "检查更新");
        if (us == UpdateState::Checking) updText = L("Checking…", "检查中…");
        else if (us == UpdateState::UpToDate) updText = L("Up to Date \xE2\x9C\x93", "已是最新 \xE2\x9C\x93");
        else if (us == UpdateState::Available) updText = latest + " \xE2\x86\x97";
        else if (us == UpdateState::Failed) updText = L("Retry Update", "重试检查");

        int bw = (cw - d(36)) / 3;
        RECT updR = {ab.left + d(12), ab.top + d(44), ab.left + d(12) + bw, ab.top + d(72)};
        RECT webR = {updR.right + d(6), ab.top + d(44), updR.right + d(6) + bw, ab.top + d(72)};
        RECT ghR  = {webR.right + d(6), ab.top + d(44), ab.right - d(12), ab.top + d(72)};
        drawRoundedRect(mem, updR, d(6), us == UpdateState::Available ? RGB(20, 48, 36) : cField, us == UpdateState::Available ? cAccent : cBorder);
        drawRoundedRect(mem, webR, d(6), cField, cBorder);
        drawRoundedRect(mem, ghR,  d(6), cField, cBorder);
        drawTextUtf8(mem, updText, updR, cAccent, DT_CENTER | DT_VCENTER, fSmall);
        drawTextUtf8(mem, L("Website\xE2\x86\x97", "官网\xE2\x86\x97"), webR, cAccent, DT_CENTER | DT_VCENTER, fSmall);
        drawTextUtf8(mem, "GitHub\xE2\x86\x97", ghR, cAccent, DT_CENTER | DT_VCENTER, fSmall);
        g_zones.push_back({updR, [us]() {
            if (us == UpdateState::Available) {
                ShellExecuteW(nullptr, L"open", L"https://github.com/lianglive/voxtap/releases/latest", nullptr, nullptr, SW_SHOWNORMAL);
            } else {
                triggerUpdateCheck();
            }
        }});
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

static bool handleRecordedKey(HWND hwnd, WPARAM wp) {
    int target = g_recordingTarget.load();
    if (target == 0) return false;
    if (wp == VK_ESCAPE) {
        g_recordingTarget.store(0);
        g_hotkeyStatus.clear();
        InvalidateRect(hwnd, nullptr, FALSE);
        return true;
    }
    if (wp == VK_SHIFT || wp == VK_CONTROL || wp == VK_MENU ||
        wp == VK_LWIN || wp == VK_RWIN || wp == VK_LSHIFT || wp == VK_RSHIFT ||
        wp == VK_LCONTROL || wp == VK_RCONTROL || wp == VK_LMENU || wp == VK_RMENU) {
        return true;
    }
    uint32_t mods = 0;
    if (GetKeyState(VK_CONTROL) & 0x8000) mods |= MOD_CONTROL;
    if (GetKeyState(VK_MENU) & 0x8000)    mods |= MOD_ALT;
    if (GetKeyState(VK_SHIFT) & 0x8000)   mods |= MOD_SHIFT;
    if ((GetKeyState(VK_LWIN) & 0x8000) || (GetKeyState(VK_RWIN) & 0x8000)) mods |= MOD_WIN;

    bool isFn = (wp >= VK_F1 && wp <= VK_F20);
    bool hasPrimaryMod = (mods & (MOD_CONTROL | MOD_ALT | MOD_WIN)) != 0;
    if (!isFn && !hasPrimaryMod) {
        g_hotkeyStatus = L("Use F1-F20 or include Ctrl/Alt/Win.", "请使用 F1-F20 或包含 Ctrl/Alt/Win 的组合键");
        positionAndShowFlyout(true);
        return true;
    }
    if (mods == MOD_CONTROL && (wp == 'C' || wp == 'V' || wp == 'X' || wp == 'Z' || wp == 'A')) {
        g_hotkeyStatus = L("System editing shortcut cannot be overridden.", "不能占用系统复制/粘贴等编辑快捷键");
        positionAndShowFlyout(true);
        return true;
    }
    KeyCombo kc{uint32_t(wp), mods};
    if ((target == 1 && g_cfg.clipboardCombo == kc) ||
        (target == 2 && g_cfg.hotkeyMode == "combo" && g_cfg.hotkeyCombo == kc)) {
        g_hotkeyStatus = L("Already assigned to the other shortcut.", "与另一个快捷键重复");
        positionAndShowFlyout(true);
        return true;
    }
    // Live RegisterHotKey conflict check
    UnregisterHotKey(g_mainHwnd, HK_ID_MAIN);
    UnregisterHotKey(g_mainHwnd, HK_ID_CLIP);
    BOOL ok = RegisterHotKey(g_mainHwnd, HK_ID_TEST, kc.mods | MOD_NOREPEAT, kc.vk);
    if (ok) UnregisterHotKey(g_mainHwnd, HK_ID_TEST);
    if (!ok) {
        syncHotkeys();
        g_hotkeyStatus = L("Shortcut already used by Windows or another app.", "该快捷键已被系统或其他软件占用");
        positionAndShowFlyout(true);
        return true;
    }
    if (target == 1) {
        g_cfg.hotkeyMode = "combo";
        g_cfg.hasCustomCombo = true;
        g_cfg.hotkeyCombo = kc;
    } else {
        g_cfg.clipboardCombo = kc;
    }
    g_recordingTarget.store(0);
    g_hotkeyStatus.clear();
    saveConfig();
    syncHotkeys();
    positionAndShowFlyout(true);
    return true;
}

static LRESULT CALLBACK flyoutProc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp) {
    switch (msg) {
        case WM_PAINT:
            paintFlyout(hwnd);
            return 0;
        case WM_CTLCOLOREDIT: {
            HDC ehdc = reinterpret_cast<HDC>(wp);
            SetTextColor(ehdc, RGB(243, 245, 244));
            SetBkColor(ehdc, RGB(28, 34, 31));
            if (!g_editBgBrush) g_editBgBrush = CreateSolidBrush(RGB(28, 34, 31));
            return reinterpret_cast<LRESULT>(g_editBgBrush);
        }
        case WM_DPICHANGED: {
            commitInlineEdit();
            positionAndShowFlyout(IsWindowVisible(hwnd) != FALSE);
            return 0;
        }
        case WM_TIMER:
            if (wp == ID_TIMER_ANIM) {
                g_animPhase += 0.025;
                InvalidateRect(hwnd, nullptr, FALSE);
            }
            return 0;
        case WM_LBUTTONDOWN: {
            POINT pt{SHORT(LOWORD(lp)), SHORT(HIWORD(lp))};
            if (!g_activeEditField.empty()) commitInlineEdit();
            if (g_route == FlyoutRoute::Home && PtInRect(&g_sliderRect, pt)) {
                g_draggingSlider = true;
                SetCapture(hwnd);
                updateSliderFromX(hwnd, pt.x);
                return 0;
            }
            auto zonesCopy = g_zones;
            for (const auto& z : zonesCopy) {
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
            if (LOWORD(wp) == WA_INACTIVE && !g_suppressAutoHide) {
                HWND other = reinterpret_cast<HWND>(lp);
                if (!other || (other != hwnd && !IsChild(hwnd, other))) {
                    g_route = FlyoutRoute::Home;
                    positionAndShowFlyout(false);
                }
            }
            return 0;
        case WM_KEYDOWN:
        case WM_SYSKEYDOWN:
            if (g_route == FlyoutRoute::Hotkey && g_recordingTarget.load() != 0) {
                if (handleRecordedKey(hwnd, wp)) return 0;
            }
            if (wp == VK_ESCAPE) {
                g_route = FlyoutRoute::Home;
                positionAndShowFlyout(false);
                return 0;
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
                SuppressHideGuard g;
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
        case WM_CLI_PROBE_DONE:
        case WM_OAI_PROBE_DONE:
        case WM_UPDATE_CHECK_DONE:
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
    voxtap::writeLog("VoxTap Windows v1.2.0 started");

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

    UINT initDpi = voxtap::currentDpi(nullptr);
    voxtap::g_flyoutHwnd = CreateWindowExW(
        WS_EX_TOOLWINDOW | WS_EX_TOPMOST, L"VoxTapFlyout", L"VoxTap", WS_POPUP,
        0, 0, voxtap::S(voxtap::kFlyWBase, initDpi), voxtap::S(440, initDpi), nullptr, nullptr, hInst, nullptr);

    // Reusable dark inline EDIT control for in-app profile editing
    voxtap::g_inlineEdit = CreateWindowExW(
        0, L"EDIT", L"", WS_CHILD | ES_AUTOHSCROLL,
        0, 0, 100, 22, voxtap::g_flyoutHwnd, nullptr, hInst, nullptr);
    if (voxtap::g_inlineEdit) {
        voxtap::g_origEditProc = reinterpret_cast<WNDPROC>(
            SetWindowLongPtrW(voxtap::g_inlineEdit, GWLP_WNDPROC, reinterpret_cast<LONG_PTR>(&voxtap::inlineEditSubProc)));
    }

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
    if (voxtap::g_editFont) DeleteObject(voxtap::g_editFont);
    if (voxtap::g_editBgBrush) DeleteObject(voxtap::g_editBgBrush);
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
