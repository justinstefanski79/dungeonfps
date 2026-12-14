// Zero-dependency 512x512 seamless PBR character texture generator for Godot 4.8 enemies
// Compile & run: g++ -O2 -std=c++17 godot/tools/generate_enemy_textures.cpp -o /tmp/gen_enemy_tex && /tmp/gen_enemy_tex

#include <cmath>
#include <cstdint>
#include <cstdio>
#include <filesystem>
#include <string>
#include <vector>

namespace fs = std::filesystem;

static uint32_t crc_table[256];
static void init_crc() {
    for (uint32_t n = 0; n < 256; n++) {
        uint32_t c = n;
        for (int k = 0; k < 8; k++) c = (c & 1) ? (0xedb88320u ^ (c >> 1)) : (c >> 1);
        crc_table[n] = c;
    }
}
static uint32_t crc32(const uint8_t* buf, size_t len) {
    uint32_t c = 0xffffffffu;
    for (size_t i = 0; i < len; i++) c = crc_table[(c ^ buf[i]) & 0xff] ^ (c >> 8);
    return c ^ 0xffffffffu;
}
static void push_be32(std::vector<uint8_t>& out, uint32_t v) {
    out.push_back((v >> 24) & 0xff); out.push_back((v >> 16) & 0xff);
    out.push_back((v >> 8) & 0xff);  out.push_back(v & 0xff);
}
static void write_chunk(std::vector<uint8_t>& out, const char type[4], const std::vector<uint8_t>& data) {
    push_be32(out, (uint32_t)data.size());
    size_t start = out.size();
    for (int i = 0; i < 4; i++) out.push_back((uint8_t)type[i]);
    out.insert(out.end(), data.begin(), data.end());
    push_be32(out, crc32(out.data() + start, out.size() - start));
}
static void write_png_rgb(const std::string& path, int w, int h, const std::vector<uint8_t>& rgb) {
    std::vector<uint8_t> raw;
    raw.reserve((size_t)h * (w * 3 + 1));
    for (int y = 0; y < h; y++) {
        raw.push_back(0);
        const uint8_t* row = rgb.data() + (size_t)y * w * 3;
        raw.insert(raw.end(), row, row + w * 3);
    }
    std::vector<uint8_t> z;
    z.push_back(0x78); z.push_back(0x01);
    size_t pos = 0;
    while (pos < raw.size()) {
        size_t chunk = std::min<size_t>(65535, raw.size() - pos);
        bool last = (pos + chunk == raw.size());
        z.push_back(last ? 0x01 : 0x00);
        uint16_t len = (uint16_t)chunk, nlen = ~len;
        z.push_back(len & 0xff); z.push_back(len >> 8);
        z.push_back(nlen & 0xff); z.push_back(nlen >> 8);
        z.insert(z.end(), raw.begin() + pos, raw.begin() + pos + chunk);
        pos += chunk;
    }
    uint32_t s1 = 1, s2 = 0;
    for (uint8_t b : raw) { s1 = (s1 + b) % 65521; s2 = (s2 + s1) % 65521; }
    push_be32(z, (s2 << 16) | s1);

    std::vector<uint8_t> png = {137, 80, 78, 71, 13, 10, 26, 10};
    std::vector<uint8_t> ihdr;
    push_be32(ihdr, w); push_be32(ihdr, h);
    ihdr.push_back(8); ihdr.push_back(2); ihdr.push_back(0); ihdr.push_back(0); ihdr.push_back(0);
    write_chunk(png, "IHDR", ihdr);
    write_chunk(png, "IDAT", z);
    write_chunk(png, "IEND", {});
    FILE* f = fopen(path.c_str(), "wb");
    if (f) { fwrite(png.data(), 1, png.size(), f); fclose(f); }
}

static inline float clampf(float x, float a, float b) { return x < a ? a : (x > b ? b : x); }
static inline float lerpf(float a, float b, float t) { return a + (b - a) * t; }
static inline uint8_t to_u8(float x) { return (uint8_t)clampf(x * 255.0f + 0.5f, 0.0f, 255.0f); }

static float hash2(int x, int y, int p, int seed) {
    x = ((x % p) + p) % p;
    y = ((y % p) + p) % p;
    uint32_t h = (uint32_t)(x * 374761393u + y * 668265263u + seed * 1442695041u);
    h = (h ^ (h >> 13)) * 1274126177u;
    return (float)((h ^ (h >> 16)) & 0xffff) / 65535.0f;
}

static float vnoise(float u, float v, int period, int seed) {
    float x = u * period, y = v * period;
    int ix = (int)floorf(x), iy = (int)floorf(y);
    float fx = x - ix, fy = y - iy;
    fx = fx * fx * (3.0f - 2.0f * fx);
    fy = fy * fy * (3.0f - 2.0f * fy);
    float a = hash2(ix, iy, period, seed);
    float b = hash2(ix + 1, iy, period, seed);
    float c = hash2(ix, iy + 1, period, seed);
    float d = hash2(ix + 1, iy + 1, period, seed);
    return lerpf(lerpf(a, b, fx), lerpf(c, d, fx), fy);
}

static float fbm(float u, float v, int base_p, int octaves, int seed) {
    float sum = 0.0f, amp = 0.5f, norm = 0.0f;
    int p = base_p;
    for (int i = 0; i < octaves; i++) {
        sum += vnoise(u, v, p, seed + i * 31) * amp;
        norm += amp;
        amp *= 0.5f;
        p *= 2;
    }
    return sum / norm;
}

static float worley(float u, float v, int cells, int seed, float* out_edge = nullptr) {
    float x = u * cells, y = v * cells;
    int ix = (int)floorf(x), iy = (int)floorf(y);
    float d1 = 1e9f, d2 = 1e9f;
    for (int dy = -1; dy <= 1; dy++) {
        for (int dx = -1; dx <= 1; dx++) {
            int cx = ix + dx, cy = iy + dy;
            float rx = cx + 0.15f + 0.70f * hash2(cx, cy, cells, seed);
            float ry = cy + 0.15f + 0.70f * hash2(cx, cy, cells, seed + 77);
            float dist = hypotf(x - rx, y - ry);
            if (dist < d1) { d2 = d1; d1 = dist; }
            else if (dist < d2) { d2 = dist; }
        }
    }
    if (out_edge) *out_edge = clampf(d2 - d1, 0.0f, 1.0f);
    return clampf(d1, 0.0f, 1.0f);
}

struct TexSet {
    int sz;
    std::vector<uint8_t> albedo, normal, rough, ao;
    std::vector<float> height;
    TexSet(int s) : sz(s), albedo(s * s * 3), normal(s * s * 3), rough(s * s * 3), ao(s * s * 3), height(s * s) {}
    void set_px(int x, int y, float r, float g, float b, float h, float rg, float aov) {
        int i = (y * sz + x) * 3;
        albedo[i] = to_u8(r); albedo[i + 1] = to_u8(g); albedo[i + 2] = to_u8(b);
        uint8_t ru = to_u8(rg), au = to_u8(aov);
        rough[i] = rough[i + 1] = rough[i + 2] = ru;
        ao[i] = ao[i + 1] = ao[i + 2] = au;
        height[y * sz + x] = h;
    }
    void compute_normals(float strength) {
        for (int y = 0; y < sz; y++) {
            for (int x = 0; x < sz; x++) {
                float hl = height[y * sz + ((x - 1 + sz) % sz)];
                float hr = height[y * sz + ((x + 1) % sz)];
                float hu = height[((y - 1 + sz) % sz) * sz + x];
                float hd = height[((y + 1) % sz) * sz + x];
                float nx = (hl - hr) * strength;
                float ny = (hu - hd) * strength;
                float nz = 1.0f;
                float inv = 1.0f / sqrtf(nx * nx + ny * ny + nz * nz);
                int i = (y * sz + x) * 3;
                normal[i]     = to_u8(nx * inv * 0.5f + 0.5f);
                normal[i + 1] = to_u8(ny * inv * 0.5f + 0.5f);
                normal[i + 2] = to_u8(nz * inv * 0.5f + 0.5f);
            }
        }
    }
    void save(const std::string& dir) {
        fs::create_directories(dir);
        write_png_rgb(dir + "/albedo.png", sz, sz, albedo);
        write_png_rgb(dir + "/normal.png", sz, sz, normal);
        write_png_rgb(dir + "/roughness.png", sz, sz, rough);
        write_png_rgb(dir + "/ao.png", sz, sz, ao);
        printf("Generated %s (512x512 PBR)\n", dir.c_str());
    }
};

int main() {
    init_crc();
    const int S = 512;
    const std::string base = "/home/justin/Documents/dungeonfps/godot/assets/textures/enemies/";

    // 1. Aged Bone (porous ivory, micro-fractures, marrow staining, grime in pits)
    {
        TexSet t(S);
        for (int y = 0; y < S; y++) for (int x = 0; x < S; x++) {
            float u = (float)x / S, v = (float)y / S;
            float grain = fbm(u * 2.0f, v * 0.5f, 8, 5, 11);
            float pores = fbm(u, v, 32, 3, 23);
            float edge = 0.0f; worley(u, v, 7, 37, &edge);
            float crack = clampf(1.0f - edge * 14.0f, 0.0f, 1.0f);
            float stain = fbm(u, v, 4, 4, 51);
            float h = 0.65f + grain * 0.22f - pores * 0.14f - crack * 0.35f;
            float r = lerpf(0.76f, 0.52f, stain) - crack * 0.34f - (1.0f - pores) * 0.06f;
            float g = lerpf(0.71f, 0.44f, stain) - crack * 0.32f - (1.0f - pores) * 0.07f;
            float b = lerpf(0.58f, 0.33f, stain) - crack * 0.28f - (1.0f - pores) * 0.06f;
            float rg = clampf(0.58f + (1.0f - grain) * 0.26f + crack * 0.20f, 0.35f, 0.96f);
            float ao = clampf(0.95f - crack * 0.55f - (1.0f - pores) * 0.15f, 0.25f, 1.0f);
            t.set_px(x, y, r, g, b, h, rg, ao);
        }
        t.compute_normals(3.2f);
        t.save(base + "aged_bone");
    }

    // 2. Demon Hide (leathery crimson-charred scales, sinew striations, wet scars)
    {
        TexSet t(S);
        for (int y = 0; y < S; y++) for (int x = 0; x < S; x++) {
            float u = (float)x / S, v = (float)y / S;
            float edge = 0.0f; float cell = worley(u, v, 14, 101, &edge);
            float sinew = fbm(u * 1.5f, v * 3.0f, 8, 5, 113);
            float char_m = fbm(u, v, 5, 4, 127);
            float ridge = clampf(edge * 4.5f, 0.0f, 1.0f);
            float h = 0.45f + (1.0f - cell) * 0.35f * ridge + sinew * 0.22f;
            float r = lerpf(0.18f, 0.54f, sinew) * (0.75f + 0.35f * ridge) * lerpf(1.0f, 0.45f, clampf(char_m * 1.4f - 0.4f, 0.0f, 1.0f));
            float g = lerpf(0.05f, 0.13f, sinew) * (0.70f + 0.30f * ridge);
            float b = lerpf(0.05f, 0.11f, sinew) * (0.75f + 0.25f * ridge);
            float rg = clampf(0.38f + (1.0f - ridge) * 0.35f + char_m * 0.22f, 0.22f, 0.88f);
            float ao = clampf(0.48f + ridge * 0.52f, 0.30f, 1.0f);
            t.set_px(x, y, r, g, b, h, rg, ao);
        }
        t.compute_normals(4.5f);
        t.save(base + "demon_hide");
    }

    // 3. Granite Flesh (cracked basalt/granite plates for Stone Brute)
    {
        TexSet t(S);
        for (int y = 0; y < S; y++) for (int x = 0; x < S; x++) {
            float u = (float)x / S, v = (float)y / S;
            float edge = 0.0f; worley(u, v, 6, 201, &edge);
            float rock = fbm(u, v, 8, 5, 211);
            float grit = fbm(u, v, 32, 3, 223);
            float fissure = clampf(1.0f - edge * 9.0f, 0.0f, 1.0f);
            float h = 0.55f + rock * 0.30f + grit * 0.12f - fissure * 0.45f;
            float base_v = 0.22f + rock * 0.22f + grit * 0.08f;
            float r = lerpf(base_v * 1.05f, 0.10f, fissure);
            float g = lerpf(base_v * 1.00f, 0.09f, fissure);
            float b = lerpf(base_v * 0.96f, 0.09f, fissure);
            float rg = clampf(0.76f + (1.0f - rock) * 0.20f, 0.55f, 0.98f);
            float ao = clampf(0.95f - fissure * 0.65f, 0.22f, 1.0f);
            t.set_px(x, y, r, g, b, h, rg, ao);
        }
        t.compute_normals(5.2f);
        t.save(base + "granite_flesh");
    }

    // 4. Tarnished Iron (hammered dark steel, rust specks, edge scratches)
    {
        TexSet t(S);
        for (int y = 0; y < S; y++) for (int x = 0; x < S; x++) {
            float u = (float)x / S, v = (float)y / S;
            float hammer = worley(u, v, 12, 307);
            float rust = clampf(fbm(u, v, 6, 4, 317) * 1.8f - 0.85f, 0.0f, 1.0f);
            float scratch = fbm(u * 4.0f, v * 0.4f, 16, 3, 331);
            float h = 0.55f + hammer * 0.22f + scratch * 0.14f - rust * 0.12f;
            float r = lerpf(0.32f + scratch * 0.12f, 0.44f, rust);
            float g = lerpf(0.34f + scratch * 0.12f, 0.22f, rust);
            float b = lerpf(0.39f + scratch * 0.13f, 0.14f, rust);
            float rg = clampf(0.28f + rust * 0.55f + (1.0f - scratch) * 0.14f, 0.20f, 0.92f);
            float ao = clampf(0.78f + hammer * 0.22f - rust * 0.20f, 0.40f, 1.0f);
            t.set_px(x, y, r, g, b, h, rg, ao);
        }
        t.compute_normals(3.6f);
        t.save(base + "tarnished_iron");
    }

    // 5. Tattered Cloth (coarse dark wool weave, blood/soot grime)
    {
        TexSet t(S);
        for (int y = 0; y < S; y++) for (int x = 0; x < S; x++) {
            float u = (float)x / S, v = (float)y / S;
            float wx = 0.5f + 0.5f * sinf(u * 6.283185f * 48.0f);
            float wy = 0.5f + 0.5f * sinf(v * 6.283185f * 48.0f);
            float weave = 0.5f * (wx + wy);
            float fold = fbm(u, v, 5, 4, 409);
            float h = 0.45f + fold * 0.35f + weave * 0.18f;
            float r = (0.14f + fold * 0.10f) * (0.85f + 0.25f * weave);
            float g = (0.12f + fold * 0.08f) * (0.85f + 0.25f * weave);
            float b = (0.13f + fold * 0.09f) * (0.85f + 0.25f * weave);
            float rg = clampf(0.86f + (1.0f - weave) * 0.12f, 0.78f, 0.99f);
            float ao = clampf(0.65f + fold * 0.35f, 0.45f, 1.0f);
            t.set_px(x, y, r, g, b, h, rg, ao);
        }
        t.compute_normals(3.0f);
        t.save(base + "tattered_cloth");
    }

    // 6. Obsidian Plate (dark volcanic glass/steel armor with sharp facets)
    {
        TexSet t(S);
        for (int y = 0; y < S; y++) for (int x = 0; x < S; x++) {
            float u = (float)x / S, v = (float)y / S;
            float edge = 0.0f; float cell = worley(u, v, 9, 503, &edge);
            float grain = fbm(u, v, 12, 4, 521);
            float h = 0.55f + (1.0f - cell) * 0.28f + grain * 0.14f;
            float r = 0.11f + grain * 0.07f + (1.0f - edge) * 0.05f;
            float g = 0.10f + grain * 0.06f + (1.0f - edge) * 0.04f;
            float b = 0.15f + grain * 0.09f + (1.0f - edge) * 0.07f;
            float rg = clampf(0.22f + grain * 0.24f, 0.14f, 0.56f);
            float ao = clampf(0.68f + edge * 0.32f, 0.45f, 1.0f);
            t.set_px(x, y, r, g, b, h, rg, ao);
        }
        t.compute_normals(4.2f);
        t.save(base + "obsidian_plate");
    }

    return 0;
}
