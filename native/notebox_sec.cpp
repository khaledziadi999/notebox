#include <cstdint>
#include <cstring>
#include <cstdlib>
#include <string>
#include <vector>
#include <fstream>
#include <unistd.h>
#include <fcntl.h>

#if defined(_WIN32)
#define NB_EXPORT __declspec(dllexport)
#else
#define NB_EXPORT __attribute__((visibility("default"))) __attribute__((used))
#endif

namespace notebox_sec {

static uint8_t g_session_scratch[64] = {0};

static void secure_zeroize(void* ptr, size_t len) {
    if (!ptr || len == 0) return;
    volatile uint8_t* p = reinterpret_cast<volatile uint8_t*>(ptr);
    while (len--) {
        *p++ = 0;
    }
}

static void secure_zeroize_string(std::string& s) {
    if (!s.empty()) {
        secure_zeroize(&s[0], s.size());
        s.clear();
    }
}

static bool constant_time_equals(const uint8_t* a, const uint8_t* b, size_t len) {
    uint8_t diff = 0;
    for (size_t i = 0; i < len; ++i) {
        diff |= static_cast<uint8_t>(a[i] ^ b[i]);
    }
    return diff == 0;
}

static bool get_random_bytes(uint8_t* out, size_t len) {
    int fd = open("/dev/urandom", O_RDONLY);
    if (fd < 0) return false;
    size_t total = 0;
    while (total < len) {
        ssize_t r = read(fd, out + total, len - total);
        if (r <= 0) {
            close(fd);
            return false;
        }
        total += static_cast<size_t>(r);
    }
    close(fd);
    return true;
}

// ======================== SHA-256 ========================
struct Sha256 {
    uint32_t state[8];
    uint64_t bitlen;
    uint8_t data[64];
    size_t datalen;

    static inline uint32_t rotr(uint32_t x, uint32_t n) { return (x >> n) | (x << (32 - n)); }

    void init() {
        datalen = 0;
        bitlen = 0;
        state[0] = 0x6a09e667; state[1] = 0xbb67ae85;
        state[2] = 0x3c6ef372; state[3] = 0xa54ff53a;
        state[4] = 0x510e527f; state[5] = 0x9b05688c;
        state[6] = 0x1f83d9ab; state[7] = 0x5be0cd19;
    }

    void transform() {
        static const uint32_t k[64] = {
            0x428a2f98,0x71374491,0xb5c0fbcf,0xe9b5dba5,0x3956c25b,0x59f111f1,0x923f82a4,0xab1c5ed5,
            0xd807aa98,0x12835b01,0x243185be,0x550c7dc3,0x72be5d74,0x80deb1fe,0x9bdc06a7,0xc19bf174,
            0xe49b69c1,0xefbe4786,0x0fc19dc6,0x240ca1cc,0x2de92c6f,0x4a7484aa,0x5cb0a9dc,0x76f988da,
            0x983e5152,0xa831c66d,0xb00327c8,0xbf597fc7,0xc6e00bf3,0xd5a79147,0x06ca6351,0x14292967,
            0x27b70a85,0x2e1b2138,0x4d2c6dfc,0x53380d13,0x650a7354,0x766a0abb,0x81c2c92e,0x92722c85,
            0xa2bfe8a1,0xa81a664b,0xc24b8b70,0xc76c51a3,0xd192e819,0xd6990624,0xf40e3585,0x106aa070,
            0x19a4c116,0x1e376c08,0x2748774c,0x34b0bcb5,0x391c0cb3,0x4ed8aa4a,0x5b9cca4f,0x682e6ff3,
            0x748f82ee,0x78a5636f,0x84c87814,0x8cc70208,0x90befffa,0xa4506ceb,0xbef9a3f7,0xc67178f2
        };
        uint32_t m[64];
        for (int i = 0, j = 0; i < 16; ++i, j += 4) {
            m[i] = (static_cast<uint32_t>(data[j]) << 24) |
                   (static_cast<uint32_t>(data[j + 1]) << 16) |
                   (static_cast<uint32_t>(data[j + 2]) << 8) |
                   (static_cast<uint32_t>(data[j + 3]));
        }
        for (int i = 16; i < 64; ++i) {
            uint32_t s0 = rotr(m[i - 15], 7) ^ rotr(m[i - 15], 18) ^ (m[i - 15] >> 3);
            uint32_t s1 = rotr(m[i - 2], 17) ^ rotr(m[i - 2], 19) ^ (m[i - 2] >> 10);
            m[i] = m[i - 16] + s0 + m[i - 7] + s1;
        }
        uint32_t a = state[0], b = state[1], c = state[2], d = state[3];
        uint32_t e = state[4], f = state[5], g = state[6], h = state[7];
        for (int i = 0; i < 64; ++i) {
            uint32_t S1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
            uint32_t ch = (e & f) ^ ((~e) & g);
            uint32_t temp1 = h + S1 + ch + k[i] + m[i];
            uint32_t S0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
            uint32_t maj = (a & b) ^ (a & c) ^ (b & c);
            uint32_t temp2 = S0 + maj;
            h = g; g = f; f = e; e = d + temp1;
            d = c; c = b; b = a; a = temp1 + temp2;
        }
        state[0] += a; state[1] += b; state[2] += c; state[3] += d;
        state[4] += e; state[5] += f; state[6] += g; state[7] += h;
        secure_zeroize(m, sizeof(m));
    }

    void update(const uint8_t* in, size_t len) {
        for (size_t i = 0; i < len; ++i) {
            data[datalen++] = in[i];
            if (datalen == 64) {
                transform();
                bitlen += 512;
                datalen = 0;
            }
        }
    }

    void final(uint8_t hash[32]) {
        size_t i = datalen;
        if (datalen < 56) {
            data[i++] = 0x80;
            while (i < 56) data[i++] = 0x00;
        } else {
            data[i++] = 0x80;
            while (i < 64) data[i++] = 0x00;
            transform();
            memset(data, 0, 56);
        }
        bitlen += datalen * 8;
        for (int j = 0; j < 8; ++j) {
            data[63 - j] = static_cast<uint8_t>((bitlen >> (j * 8)) & 0xff);
        }
        transform();
        for (int j = 0; j < 4; ++j) {
            for (int k = 0; k < 8; ++k) {
                hash[k * 4 + j] = static_cast<uint8_t>((state[k] >> (24 - j * 8)) & 0xff);
            }
        }
        secure_zeroize(data, sizeof(data));
        secure_zeroize(state, sizeof(state));
    }
};

static void sha256(const uint8_t* data, size_t len, uint8_t out[32]) {
    Sha256 ctx;
    ctx.init();
    ctx.update(data, len);
    ctx.final(out);
}

static void hmac_sha256(const uint8_t* key, size_t keyLen, const uint8_t* msg, size_t msgLen, uint8_t out[32]) {
    uint8_t k_pad[64];
    memset(k_pad, 0, 64);
    if (keyLen > 64) {
        sha256(key, keyLen, k_pad);
    } else {
        memcpy(k_pad, key, keyLen);
    }

    uint8_t i_key_pad[64], o_key_pad[64];
    for (int i = 0; i < 64; ++i) {
        i_key_pad[i] = k_pad[i] ^ 0x36;
        o_key_pad[i] = k_pad[i] ^ 0x5c;
    }

    uint8_t inner_hash[32];
    Sha256 inner;
    inner.init();
    inner.update(i_key_pad, 64);
    inner.update(msg, msgLen);
    inner.final(inner_hash);

    Sha256 outer;
    outer.init();
    outer.update(o_key_pad, 64);
    outer.update(inner_hash, 32);
    outer.final(out);

    secure_zeroize(k_pad, sizeof(k_pad));
    secure_zeroize(i_key_pad, sizeof(i_key_pad));
    secure_zeroize(o_key_pad, sizeof(o_key_pad));
    secure_zeroize(inner_hash, sizeof(inner_hash));
}

// ======================== ChaCha20 ========================
static inline uint32_t rotl32(uint32_t v, int c) { return (v << c) | (v >> (32 - c)); }

static inline void quarter_round(uint32_t& a, uint32_t& b, uint32_t& c, uint32_t& d) {
    a += b; d ^= a; d = rotl32(d, 16);
    c += d; b ^= c; b = rotl32(b, 12);
    a += b; d ^= a; d = rotl32(d, 8);
    c += d; b ^= c; b = rotl32(b, 7);
}

static inline uint32_t load_le32(const uint8_t* p) {
    return static_cast<uint32_t>(p[0]) |
           (static_cast<uint32_t>(p[1]) << 8) |
           (static_cast<uint32_t>(p[2]) << 16) |
           (static_cast<uint32_t>(p[3]) << 24);
}

static void chacha20_block(const uint8_t key[32], uint32_t counter, const uint8_t nonce[12], uint8_t out[64]) {
    uint32_t state[16];
    state[0] = 0x61707865; state[1] = 0x3320646e; state[2] = 0x79622d32; state[3] = 0x6b206574;
    for (int i = 0; i < 8; ++i) state[4 + i] = load_le32(key + i * 4);
    state[12] = counter;
    for (int i = 0; i < 3; ++i) state[13 + i] = load_le32(nonce + i * 4);

    uint32_t working[16];
    memcpy(working, state, sizeof(state));
    for (int i = 0; i < 10; ++i) {
        quarter_round(working[0], working[4], working[8],  working[12]);
        quarter_round(working[1], working[5], working[9],  working[13]);
        quarter_round(working[2], working[6], working[10], working[14]);
        quarter_round(working[3], working[7], working[11], working[15]);
        quarter_round(working[0], working[5], working[10], working[15]);
        quarter_round(working[1], working[6], working[11], working[12]);
        quarter_round(working[2], working[7], working[8],  working[13]);
        quarter_round(working[3], working[4], working[9],  working[14]);
    }
    for (int i = 0; i < 16; ++i) {
        uint32_t v = working[i] + state[i];
        out[i * 4 + 0] = static_cast<uint8_t>(v & 0xff);
        out[i * 4 + 1] = static_cast<uint8_t>((v >> 8) & 0xff);
        out[i * 4 + 2] = static_cast<uint8_t>((v >> 16) & 0xff);
        out[i * 4 + 3] = static_cast<uint8_t>((v >> 24) & 0xff);
    }
    secure_zeroize(state, sizeof(state));
    secure_zeroize(working, sizeof(working));
}

static void chacha20_xor(const uint8_t key[32], const uint8_t nonce[12], const uint8_t* in, uint8_t* out, size_t len) {
    uint8_t keystream[64];
    uint32_t counter = 1;
    size_t offset = 0;
    while (offset < len) {
        chacha20_block(key, counter++, nonce, keystream);
        size_t chunk = (len - offset < 64) ? (len - offset) : 64;
        for (size_t i = 0; i < chunk; ++i) {
            out[offset + i] = in[offset + i] ^ keystream[i];
        }
        offset += chunk;
    }
    secure_zeroize(keystream, sizeof(keystream));
}

// ======================== Base64 ========================
static const char B64_TABLE[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";

static std::string base64_encode(const uint8_t* data, size_t len) {
    std::string out;
    out.reserve(((len + 2) / 3) * 4);
    for (size_t i = 0; i < len; i += 3) {
        uint32_t n = static_cast<uint32_t>(data[i]) << 16;
        if (i + 1 < len) n |= static_cast<uint32_t>(data[i + 1]) << 8;
        if (i + 2 < len) n |= static_cast<uint32_t>(data[i + 2]);
        out.push_back(B64_TABLE[(n >> 18) & 63]);
        out.push_back(B64_TABLE[(n >> 12) & 63]);
        out.push_back((i + 1 < len) ? B64_TABLE[(n >> 6) & 63] : '=');
        out.push_back((i + 2 < len) ? B64_TABLE[n & 63] : '=');
    }
    return out;
}

static int b64_val(unsigned char c) {
    if (c >= 'A' && c <= 'Z') return c - 'A';
    if (c >= 'a' && c <= 'z') return c - 'a' + 26;
    if (c >= '0' && c <= '9') return c - '0' + 52;
    if (c == '+') return 62;
    if (c == '/') return 63;
    return -1;
}

static bool base64_decode(const std::string& in, std::vector<uint8_t>& out) {
    out.clear();
    if (in.size() % 4 != 0) return false;
    out.reserve((in.size() / 4) * 3);
    for (size_t i = 0; i < in.size(); i += 4) {
        int a = b64_val(in[i]);
        int b = b64_val(in[i + 1]);
        int c = (in[i + 2] == '=') ? 0 : b64_val(in[i + 2]);
        int d = (in[i + 3] == '=') ? 0 : b64_val(in[i + 3]);
        if (a < 0 || b < 0 || c < 0 || d < 0) return false;
        uint32_t n = (a << 18) | (b << 12) | (c << 6) | d;
        out.push_back(static_cast<uint8_t>((n >> 16) & 0xff));
        if (in[i + 2] != '=') out.push_back(static_cast<uint8_t>((n >> 8) & 0xff));
        if (in[i + 3] != '=') out.push_back(static_cast<uint8_t>(n & 0xff));
    }
    return true;
}

// ======================== Key Derivation & E2EE (Compatible with Android Kotlin v4) ========================
static void derive_chat_keys(const std::string& chatId, uint8_t encKey[32], uint8_t macKey[32]) {
    const uint8_t pepper[] = { 0x4e,0x42,0x5f,0x56,0x32,0x5f,0x39,0x39,0x21,0x73,0x65,0x63,0x5f,0x4b,0x37,0x23 };
    std::vector<uint8_t> seed;
    seed.insert(seed.end(), pepper, pepper + sizeof(pepper));
    seed.insert(seed.end(), chatId.begin(), chatId.end());

    const char* encLabel = "ENC_KEY_CHACHA20";
    const char* macLabel = "MAC_KEY_HMAC256";
    hmac_sha256(seed.data(), seed.size(), reinterpret_cast<const uint8_t*>(encLabel), strlen(encLabel), encKey);
    hmac_sha256(seed.data(), seed.size(), reinterpret_cast<const uint8_t*>(macLabel), strlen(macLabel), macKey);

    memcpy(g_session_scratch, encKey, 32);
    memcpy(g_session_scratch + 32, macKey, 32);
    secure_zeroize(seed.data(), seed.size());
}

static std::string encrypt_message(const std::string& plain, const std::string& chatId) {
    uint8_t encKey[32], macKey[32], nonce[12];
    derive_chat_keys(chatId, encKey, macKey);
    if (!get_random_bytes(nonce, sizeof(nonce))) {
        secure_zeroize(encKey, 32);
        secure_zeroize(macKey, 32);
        return "";
    }

    std::vector<uint8_t> payload(12 + plain.size() + 32);
    memcpy(payload.data(), nonce, 12);
    chacha20_xor(encKey, nonce, reinterpret_cast<const uint8_t*>(plain.data()), payload.data() + 12, plain.size());
    hmac_sha256(macKey, 32, payload.data(), 12 + plain.size(), payload.data() + 12 + plain.size());

    std::string encoded = "V2:" + base64_encode(payload.data(), payload.size());

    secure_zeroize(encKey, 32);
    secure_zeroize(macKey, 32);
    secure_zeroize(nonce, 12);
    secure_zeroize(payload.data(), payload.size());
    return encoded;
}

static std::string decrypt_message(const std::string& cipher, const std::string& chatId) {
    if (cipher.size() < 4 || cipher.substr(0, 3) != "V2:") {
        return cipher;
    }
    std::vector<uint8_t> payload;
    if (!base64_decode(cipher.substr(3), payload) || payload.size() < 44) {
        return "[Encrypted Message]";
    }

    uint8_t encKey[32], macKey[32], expectedMac[32];
    derive_chat_keys(chatId, encKey, macKey);

    size_t ctLen = payload.size() - 12 - 32;
    hmac_sha256(macKey, 32, payload.data(), 12 + ctLen, expectedMac);

    bool valid = constant_time_equals(expectedMac, payload.data() + 12 + ctLen, 32);
    std::string plain;
    if (valid) {
        plain.resize(ctLen);
        chacha20_xor(encKey, payload.data(), payload.data() + 12, reinterpret_cast<uint8_t*>(&plain[0]), ctLen);
    } else {
        plain = "[Integrity Check Failed]";
    }

    secure_zeroize(encKey, 32);
    secure_zeroize(macKey, 32);
    secure_zeroize(expectedMac, 32);
    secure_zeroize(payload.data(), payload.size());
    return plain;
}

static std::string hash_pin(const std::string& pin) {
    const uint8_t salt[] = { 0x91,0x3a,0x77,0x2f,0x55,0x6e,0x6f,0x74,0x65,0x62,0x6f,0x78,0x70,0x69,0x6e,0x21 };
    uint8_t out[32];
    hmac_sha256(salt, sizeof(salt), reinterpret_cast<const uint8_t*>(pin.data()), pin.size(), out);
    for (int i = 0; i < 1000; ++i) {
        hmac_sha256(salt, sizeof(salt), out, 32, out);
    }
    std::string b64 = base64_encode(out, 32);
    secure_zeroize(out, 32);
    return b64;
}

static bool verify_pin(const std::string& inputPin, const std::string& storedHash) {
    std::string computed = hash_pin(inputPin);
    bool match = (computed.size() == storedHash.size()) &&
                 constant_time_equals(reinterpret_cast<const uint8_t*>(computed.data()),
                                      reinterpret_cast<const uint8_t*>(storedHash.data()),
                                      computed.size());
    secure_zeroize_string(computed);
    return match;
}

static int check_environment() {
    int flags = 0;
#if defined(__ANDROID__) || defined(__linux__)
    std::ifstream statusFile("/proc/self/status");
    std::string line;
    while (std::getline(statusFile, line)) {
        if (line.rfind("TracerPid:", 0) == 0) {
            if (atoi(line.substr(10).c_str()) != 0) flags |= 1;
            break;
        }
    }
    const char* rootPaths[] = {
        "/system/bin/su", "/system/xbin/su", "/sbin/su",
        "/su/bin/su", "/data/local/xbin/su", "/data/local/bin/su"
    };
    for (const char* p : rootPaths) {
        if (access(p, F_OK) == 0) { flags |= 2; break; }
    }
    std::ifstream mapsFile("/proc/self/maps");
    while (std::getline(mapsFile, line)) {
        if (line.find("frida") != std::string::npos ||
            line.find("xposed") != std::string::npos ||
            line.find("substrate") != std::string::npos) {
            flags |= 4;
            break;
        }
    }
#elif defined(__APPLE__)
    const char* jbPaths[] = {
        "/Applications/Cydia.app", "/Library/MobileSubstrate/MobileSubstrate.dylib",
        "/bin/bash", "/usr/sbin/sshd", "/etc/apt", "/private/var/lib/apt/"
    };
    for (const char* p : jbPaths) {
        if (access(p, F_OK) == 0) { flags |= 2; break; }
    }
#endif
    return flags;
}

static char* alloc_cstr(const std::string& s) {
    char* out = static_cast<char*>(malloc(s.size() + 1));
    if (out) {
        memcpy(out, s.data(), s.size());
        out[s.size()] = '\0';
    }
    return out;
}

} // namespace notebox_sec

// ======================== C ABI EXPORTS FOR DART FFI ========================
extern "C" {

NB_EXPORT char* nb_encrypt(const char* plainText, const char* chatId) {
    if (!plainText || !chatId) return notebox_sec::alloc_cstr("");
    std::string p(plainText), c(chatId);
    std::string res = notebox_sec::encrypt_message(p, c);
    notebox_sec::secure_zeroize_string(p);
    notebox_sec::secure_zeroize_string(c);
    return notebox_sec::alloc_cstr(res);
}

NB_EXPORT char* nb_decrypt(const char* cipherText, const char* chatId) {
    if (!cipherText || !chatId) return notebox_sec::alloc_cstr("");
    std::string ct(cipherText), c(chatId);
    std::string res = notebox_sec::decrypt_message(ct, c);
    char* out = notebox_sec::alloc_cstr(res);
    notebox_sec::secure_zeroize_string(res);
    notebox_sec::secure_zeroize_string(ct);
    notebox_sec::secure_zeroize_string(c);
    return out;
}

NB_EXPORT char* nb_hash_pin(const char* pin) {
    if (!pin) return notebox_sec::alloc_cstr("");
    std::string p(pin);
    std::string h = notebox_sec::hash_pin(p);
    notebox_sec::secure_zeroize_string(p);
    return notebox_sec::alloc_cstr(h);
}

NB_EXPORT int32_t nb_verify_pin(const char* inputPin, const char* storedHash) {
    if (!inputPin || !storedHash) return 0;
    std::string p(inputPin), h(storedHash);
    bool ok = notebox_sec::verify_pin(p, h);
    notebox_sec::secure_zeroize_string(p);
    notebox_sec::secure_zeroize_string(h);
    return ok ? 1 : 0;
}

NB_EXPORT int32_t nb_check_environment() {
    return static_cast<int32_t>(notebox_sec::check_environment());
}

NB_EXPORT void nb_zeroize_session() {
    notebox_sec::secure_zeroize(notebox_sec::g_session_scratch, sizeof(notebox_sec::g_session_scratch));
}

NB_EXPORT void nb_free_string(char* ptr) {
    if (ptr) {
        notebox_sec::secure_zeroize(ptr, strlen(ptr));
        free(ptr);
    }
}

} // extern "C"
