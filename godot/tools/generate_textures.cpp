// High-resolution 1024x1024 seamless procedural PBR texture generator for Crypts of Ash & Iron (Godot 4)
// Compile: g++ -O2 -std=c++17 godot/tools/generate_textures.cpp -o /tmp/gen_tex -lz
// Run:     /tmp/gen_tex godot/assets/textures

#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <algorithm>
#include <filesystem>
#include <string>
#include <vector>

namespace fs = std::filesystem;

constexpr int TEX_SIZE = 1024;
constexpr float PI = 3.14159265358979323846f;

static inline float clampf(float v, float lo, float hi) { return v < lo ? lo : (v > hi ? hi : v); }
static inline float lerpf(float a, float b, float t) { return a + (b - a) * t; }
static inline float smoothstep(float e0, float e1, float x) {
    float t = clampf((x - e0) / (e1 - e0), 0.0f, 1.0f);
    return t * t * (3.0f - 2.0f * t);
}

struct RGB {
    float r = 0, g = 0, b = 0;
    RGB operator+(const RGB& o) const { return {r + o.r, g + o.g, b + o.b}; }
    RGB operator*(float s) const { return {r * s, g * s, b * s}; }
};

static inline RGB mixRGB(const RGB& a, const RGB& b, float t) {
    return {lerpf(a.r, b.r, t), lerpf(a.g, b.g, t), lerpf(a.b, b.b, t)};
}

static inline uint32_t hashInt(int x, int y, int period, uint32_t seed) {
    x = ((x % period) + period) % period;
    y = ((y % period) + period) % period;
    uint32_t h = static_cast<uint32_t>(x) * 374761393u + static_cast<uint32_t>(y) * 668265263u + seed * 1442695041u;
    h = (h ^ (h >> 13)) * 1274126177u;
    return h ^ (h >> 16);
}

static inline float hashF(int x, int y, int period, uint32_t seed) {
    return static_cast<float>(hashInt(x, y, period, seed) & 0xFFFFu) / 65535.0f;
}

static float valueNoise(float u, float v, int period, uint32_t seed) {
    float x = u * period;
    float y = v * period;
    int ix = static_cast<int>(std::floor(x));
    int iy = static_cast<int>(std::floor(y));
    float fx = x - ix;
    float fy = y - iy;
    fx = fx * fx * (3.0f - 2.0f * fx);
    fy = fy * fy * (3.0f - 2.0f * fy);
    float a = hashF(ix, iy, period, seed);
    float b = hashF(ix + 1, iy, period, seed);
    float c = hashF(ix, iy + 1, period, seed);
    float d = hashF(ix + 1, iy + 1, period, seed);
    return lerpf(lerpf(a, b, fx), lerpf(c, d, fx), fy);
}

static float fbm(float u, float v, int basePeriod, int octaves, uint32_t seed) {
    float sum = 0.0f;
    float amp = 0.5f;
    float norm = 0.0f;
    int p = basePeriod;
    for (int i = 0; i < octaves; ++i) {
        sum += valueNoise(u, v, p, seed + static_cast<uint32_t>(i) * 97u) * amp;
        norm += amp;
        amp *= 0.5f;
        p *= 2;
    }
    return sum / norm;
}

struct VoronoiResult {
    float f1;      // distance to closest cell center
    float edge;    // f2 - f1 (0 right on cell border!)
    float cellId;  // 0..1 random per-cell ID
};

static VoronoiResult voronoi(float u, float v, int cells, uint32_t seed) {
    float cx = u * cells;
    float cy = v * cells;
    int ix = static_cast<int>(std::floor(cx));
    int iy = static_cast<int>(std::floor(cy));
    float d1 = 10.0f, d2 = 10.0f;
    float bestId = 0.0f;
    for (int dy = -1; dy <= 1; ++dy) {
        for (int dx = -1; dx <= 1; ++dx) {
            int nx = ix + dx;
            int ny = iy + dy;
            float px = nx + 0.12f + 0.76f * hashF(nx, ny, cells, seed);
            float py = ny + 0.12f + 0.76f * hashF(nx, ny, cells, seed + 53u);
            float dist = std::sqrt((cx - px) * (cx - px) + (cy - py) * (cy - py));
            if (dist < d1) {
                d2 = d1;
                d1 = dist;
                bestId = hashF(nx, ny, cells, seed + 131u);
            } else if (dist < d2) {
                d2 = dist;
            }
        }
    }
    return {d1, d2 - d1, bestId};
}

// Zero-dependency valid PNG writer (stored DEFLATE blocks + CRC32 + Adler32)
static uint32_t calcCRC32(const uint8_t* data, size_t len) {
    uint32_t crc = 0xFFFFFFFFu;
    for (size_t i = 0; i < len; ++i) {
        crc ^= data[i];
        for (int b = 0; b < 8; ++b) {
            crc = (crc >> 1) ^ (0xEDB88320u & (-(crc & 1u)));
        }
    }
    return ~crc;
}

static uint32_t calcAdler32(const uint8_t* data, size_t len) {
    uint32_t a = 1, b = 0;
    for (size_t i = 0; i < len; ++i) {
        a = (a + data[i]) % 65521u;
        b = (b + a) % 65521u;
    }
    return (b << 16) | a;
}

static void writeBE32(std::vector<uint8_t>& out, uint32_t v) {
    out.push_back((v >> 24) & 0xFF);
    out.push_back((v >> 16) & 0xFF);
    out.push_back((v >> 8) & 0xFF);
    out.push_back(v & 0xFF);
}

static void appendChunk(std::vector<uint8_t>& png, const char type[4], const uint8_t* data, size_t len) {
    writeBE32(png, static_cast<uint32_t>(len));
    size_t start = png.size();
    png.insert(png.end(), type, type + 4);
    if (len > 0) png.insert(png.end(), data, data + len);
    uint32_t crc = calcCRC32(png.data() + start, len + 4);
    writeBE32(png, crc);
}

static bool savePNG_RGB(const std::string& path, int w, int h, const std::vector<uint8_t>& rgb) {
    std::vector<uint8_t> raw(h * (1 + w * 3));
    for (int y = 0; y < h; ++y) {
        raw[y * (1 + w * 3)] = 0; // Filter: None
        std::memcpy(&raw[y * (1 + w * 3) + 1], &rgb[y * w * 3], w * 3);
    }

    // Wrap raw scanlines in valid zlib stored-block stream
    std::vector<uint8_t> zstream;
    zstream.reserve(raw.size() + 512);
    zstream.push_back(0x78); // CMF
    zstream.push_back(0x01); // FLG
    size_t pos = 0;
    while (pos < raw.size()) {
        size_t chunk = std::min<size_t>(65535u, raw.size() - pos);
        uint8_t finalFlag = (pos + chunk >= raw.size()) ? 1u : 0u;
        zstream.push_back(finalFlag);
        uint16_t len16 = static_cast<uint16_t>(chunk);
        uint16_t nlen16 = static_cast<uint16_t>(~len16);
        zstream.push_back(len16 & 0xFF);
        zstream.push_back((len16 >> 8) & 0xFF);
        zstream.push_back(nlen16 & 0xFF);
        zstream.push_back((nlen16 >> 8) & 0xFF);
        zstream.insert(zstream.end(), raw.begin() + pos, raw.begin() + pos + chunk);
        pos += chunk;
    }
    writeBE32(zstream, calcAdler32(raw.data(), raw.size()));

    std::vector<uint8_t> png;
    const uint8_t sig[8] = {137, 80, 78, 71, 13, 10, 26, 10};
    png.insert(png.end(), sig, sig + 8);

    std::vector<uint8_t> ihdr;
    writeBE32(ihdr, w);
    writeBE32(ihdr, h);
    ihdr.push_back(8); // bit depth
    ihdr.push_back(2); // color type: RGB
    ihdr.push_back(0); // compression
    ihdr.push_back(0); // filter
    ihdr.push_back(0); // interlace
    appendChunk(png, "IHDR", ihdr.data(), ihdr.size());
    appendChunk(png, "IDAT", zstream.data(), zstream.size());
    appendChunk(png, "IEND", nullptr, 0);

    FILE* f = std::fopen(path.c_str(), "wb");
    if (!f) return false;
    std::fwrite(png.data(), 1, png.size(), f);
    std::fclose(f);
    return true;
}

static bool savePNG_Gray(const std::string& path, int w, int h, const std::vector<float>& gray) {
    std::vector<uint8_t> rgb(w * h * 3);
    for (int i = 0; i < w * h; ++i) {
        uint8_t v = static_cast<uint8_t>(clampf(gray[i], 0.0f, 1.0f) * 255.0f + 0.5f);
        rgb[i * 3 + 0] = v;
        rgb[i * 3 + 1] = v;
        rgb[i * 3 + 2] = v;
    }
    return savePNG_RGB(path, w, h, rgb);
}

static void computeNormalFromHeight(const std::vector<float>& height, int w, int h, float strength,
                                    std::vector<uint8_t>& outNormalRGB) {
    outNormalRGB.resize(w * h * 3);
    auto at = [&](int x, int y) {
        x = ((x % w) + w) % w;
        y = ((y % h) + h) % h;
        return height[y * w + x];
    };
    for (int y = 0; y < h; ++y) {
        for (int x = 0; x < w; ++x) {
            float tl = at(x - 1, y - 1), tc = at(x, y - 1), tr = at(x + 1, y - 1);
            float ml = at(x - 1, y),                         mr = at(x + 1, y);
            float bl = at(x - 1, y + 1), bc = at(x, y + 1), br = at(x + 1, y + 1);
            float dx = (tr + 2.0f * mr + br) - (tl + 2.0f * ml + bl);
            float dy = (bl + 2.0f * bc + br) - (tl + 2.0f * tc + tr);
            float nx = -dx * strength;
            float ny = -dy * strength; // Godot OpenGL normal map (+Y up)
            float nz = 1.0f;
            float inv = 1.0f / std::sqrt(nx * nx + ny * ny + nz * nz);
            nx *= inv; ny *= inv; nz *= inv;
            int idx = (y * w + x) * 3;
            outNormalRGB[idx + 0] = static_cast<uint8_t>(clampf(nx * 0.5f + 0.5f, 0.0f, 1.0f) * 255.0f);
            outNormalRGB[idx + 1] = static_cast<uint8_t>(clampf(ny * 0.5f + 0.5f, 0.0f, 1.0f) * 255.0f);
            outNormalRGB[idx + 2] = static_cast<uint8_t>(clampf(nz * 0.5f + 0.5f, 0.0f, 1.0f) * 255.0f);
        }
    }
}

struct PBRBuffers {
    std::vector<uint8_t> albedo;
    std::vector<uint8_t> emissive;
    std::vector<float> height;
    std::vector<float> roughness;
    std::vector<float> ao;
    bool hasEmissive = false;

    PBRBuffers()
        : albedo(TEX_SIZE * TEX_SIZE * 3, 0),
          emissive(TEX_SIZE * TEX_SIZE * 3, 0),
          height(TEX_SIZE * TEX_SIZE, 0.5f),
          roughness(TEX_SIZE * TEX_SIZE, 0.8f),
          ao(TEX_SIZE * TEX_SIZE, 1.0f) {}

    void setAlbedo(int i, const RGB& c) {
        albedo[i * 3 + 0] = static_cast<uint8_t>(clampf(c.r, 0.0f, 1.0f) * 255.0f);
        albedo[i * 3 + 1] = static_cast<uint8_t>(clampf(c.g, 0.0f, 1.0f) * 255.0f);
        albedo[i * 3 + 2] = static_cast<uint8_t>(clampf(c.b, 0.0f, 1.0f) * 255.0f);
    }

    void setEmissive(int i, const RGB& c) {
        emissive[i * 3 + 0] = static_cast<uint8_t>(clampf(c.r, 0.0f, 1.0f) * 255.0f);
        emissive[i * 3 + 1] = static_cast<uint8_t>(clampf(c.g, 0.0f, 1.0f) * 255.0f);
        emissive[i * 3 + 2] = static_cast<uint8_t>(clampf(c.b, 0.0f, 1.0f) * 255.0f);
    }
};

static void savePBR(const std::string& dir, const PBRBuffers& b, float normalStrength) {
    fs::create_directories(dir);
    std::vector<uint8_t> normalRGB;
    computeNormalFromHeight(b.height, TEX_SIZE, TEX_SIZE, normalStrength, normalRGB);
    savePNG_RGB(dir + "/albedo.png", TEX_SIZE, TEX_SIZE, b.albedo);
    savePNG_RGB(dir + "/normal.png", TEX_SIZE, TEX_SIZE, normalRGB);
    savePNG_Gray(dir + "/roughness.png", TEX_SIZE, TEX_SIZE, b.roughness);
    savePNG_Gray(dir + "/ao.png", TEX_SIZE, TEX_SIZE, b.ao);
    if (b.hasEmissive) {
        savePNG_RGB(dir + "/emissive.png", TEX_SIZE, TEX_SIZE, b.emissive);
    }
    std::printf("  [OK] %s (1024x1024%s)\n", dir.c_str(), b.hasEmissive ? " + emissive" : "");
}

static void genStoneBrick(const std::string& outDir) {
    PBRBuffers b;
    constexpr int ROWS = 8;
    constexpr int COLS = 4;
    for (int y = 0; y < TEX_SIZE; ++y) {
        float v = static_cast<float>(y) / TEX_SIZE;
        for (int x = 0; x < TEX_SIZE; ++x) {
            float u = static_cast<float>(x) / TEX_SIZE;
            int idx = y * TEX_SIZE + x;

            // Warp brick edges slightly for hand-hewn medieval stonework
            float warp = (fbm(u, v, 8, 3, 11u) - 0.5f) * 0.016f;
            float rowF = (v + warp) * ROWS;
            int row = static_cast<int>(std::floor(rowF));
            float by = rowF - row;
            float offset = (row & 1) ? 0.5f : 0.0f;
            float colF = (u + warp * 0.6f) * COLS + offset;
            int col = static_cast<int>(std::floor(colF));
            float bx = colF - col;

            float brickSeed = hashF(col, row, 16, 203u);
            float edgeX = std::min(bx, 1.0f - bx);
            float edgeY = std::min(by, 1.0f - by);
            float mortar = smoothstep(0.022f, 0.068f, edgeX) * smoothstep(0.036f, 0.095f, edgeY);

            float macro = fbm(u, v, 6, 4, 31u);
            float micro = fbm(u, v, 32, 4, 71u);
            VoronoiResult cr = voronoi(u, v, 10, 99u);
            float crack = smoothstep(0.015f, 0.055f, cr.edge);

            float h = mortar * (0.55f + 0.14f * brickSeed + 0.22f * macro + 0.14f * micro) * lerpf(0.72f, 1.0f, crack);
            b.height[idx] = clampf(h, 0.0f, 1.0f);

            RGB baseStone = mixRGB({0.20f, 0.19f, 0.21f}, {0.36f, 0.33f, 0.30f}, brickSeed * 0.55f + macro * 0.45f);
            baseStone = mixRGB(baseStone, {0.14f, 0.13f, 0.14f}, (1.0f - micro) * 0.35f);
            RGB mortarCol = {0.09f, 0.085f, 0.09f};
            RGB colOut = mixRGB(mortarCol, baseStone * lerpf(0.55f, 1.0f, crack), mortar);
            b.setAlbedo(idx, colOut);

            b.roughness[idx] = clampf(lerpf(0.94f, 0.72f + 0.18f * (1.0f - micro), mortar), 0.25f, 0.98f);
            b.ao[idx] = clampf(lerpf(0.32f, 1.0f, mortar) * lerpf(0.65f, 1.0f, crack), 0.2f, 1.0f);
        }
    }
    savePBR(outDir + "/stone_brick", b, 3.6f);
}

static void genFlagstone(const std::string& outDir) {
    PBRBuffers b;
    for (int y = 0; y < TEX_SIZE; ++y) {
        float v = static_cast<float>(y) / TEX_SIZE;
        for (int x = 0; x < TEX_SIZE; ++x) {
            float u = static_cast<float>(x) / TEX_SIZE;
            int idx = y * TEX_SIZE + x;

            float warp = (fbm(u, v, 6, 3, 401u) - 0.5f) * 0.03f;
            VoronoiResult slabs = voronoi(u + warp, v + warp, 6, 419u);
            VoronoiResult cracks = voronoi(u, v, 14, 433u);
            float slabMask = smoothstep(0.025f, 0.075f, slabs.edge);
            float crackMask = smoothstep(0.012f, 0.042f, cracks.edge);

            float macro = fbm(u, v, 8, 4, 449u);
            float micro = fbm(u, v, 32, 3, 461u);
            // Damp puddles in low spots
            float puddle = smoothstep(0.56f, 0.72f, fbm(u, v, 4, 3, 479u)) * slabMask;

            float h = slabMask * (0.48f + 0.18f * slabs.cellId + 0.22f * macro + 0.12f * micro) * lerpf(0.75f, 1.0f, crackMask);
            h = lerpf(h, 0.45f, puddle * 0.65f);
            b.height[idx] = clampf(h, 0.0f, 1.0f);

            RGB stone = mixRGB({0.16f, 0.16f, 0.18f}, {0.31f, 0.29f, 0.27f}, slabs.cellId * 0.5f + macro * 0.5f);
            stone = stone * lerpf(0.55f, 1.0f, crackMask);
            stone = mixRGB(stone, stone * 0.62f, puddle); // Wet stone darkens!
            RGB seam = {0.07f, 0.07f, 0.08f};
            b.setAlbedo(idx, mixRGB(seam, stone, slabMask));

            float rough = lerpf(0.95f, 0.78f + 0.14f * (1.0f - micro), slabMask);
            rough = lerpf(rough, 0.14f, puddle); // Glossy wet puddle reflection!
            b.roughness[idx] = clampf(rough, 0.12f, 0.98f);
            b.ao[idx] = clampf(lerpf(0.30f, 1.0f, slabMask) * lerpf(0.68f, 1.0f, crackMask), 0.2f, 1.0f);
        }
    }
    savePBR(outDir + "/flagstone", b, 3.4f);
}

static void genMossStone(const std::string& outDir) {
    PBRBuffers b;
    for (int y = 0; y < TEX_SIZE; ++y) {
        float v = static_cast<float>(y) / TEX_SIZE;
        for (int x = 0; x < TEX_SIZE; ++x) {
            float u = static_cast<float>(x) / TEX_SIZE;
            int idx = y * TEX_SIZE + x;

            VoronoiResult blocks = voronoi(u, v, 7, 601u);
            float blockMask = smoothstep(0.025f, 0.08f, blocks.edge);
            float macro = fbm(u, v, 6, 4, 613u);
            float micro = fbm(u, v, 32, 4, 631u);
            float mossField = fbm(u, v, 5, 4, 647u) + (1.0f - blockMask) * 0.35f;
            float mossMask = smoothstep(0.50f, 0.74f, mossField);

            float stoneH = blockMask * (0.50f + 0.25f * macro + 0.15f * micro);
            float mossH = 0.65f + 0.25f * fbm(u, v, 48, 3, 661u);
            b.height[idx] = clampf(lerpf(stoneH, mossH, mossMask), 0.0f, 1.0f);

            RGB stone = mixRGB({0.14f, 0.16f, 0.15f}, {0.26f, 0.27f, 0.25f}, blocks.cellId * 0.5f + macro * 0.5f);
            RGB moss = mixRGB({0.07f, 0.17f, 0.06f}, {0.17f, 0.32f, 0.10f}, micro);
            b.setAlbedo(idx, mixRGB(stone * lerpf(0.45f, 1.0f, blockMask), moss, mossMask));

            b.roughness[idx] = clampf(lerpf(0.48f + 0.25f * (1.0f - micro), 0.94f, mossMask), 0.3f, 0.98f);
            b.ao[idx] = clampf(lerpf(0.35f, 1.0f, blockMask) * lerpf(1.0f, 0.78f, mossMask), 0.25f, 1.0f);
        }
    }
    savePBR(outDir + "/moss_stone", b, 3.2f);
}

static void genObsidianRune(const std::string& outDir) {
    PBRBuffers b;
    b.hasEmissive = true;
    for (int y = 0; y < TEX_SIZE; ++y) {
        float v = static_cast<float>(y) / TEX_SIZE;
        for (int x = 0; x < TEX_SIZE; ++x) {
            float u = static_cast<float>(x) / TEX_SIZE;
            int idx = y * TEX_SIZE + x;

            float macro = fbm(u, v, 8, 4, 809u);
            float micro = fbm(u, v, 32, 4, 821u);
            VoronoiResult facets = voronoi(u, v, 8, 827u);

            // Carved geometric demonic rune band across mid-height
            float band = smoothstep(0.14f, 0.02f, std::abs(v - 0.5f));
            float glyphCell = std::fmod(u * 8.0f, 1.0f);
            float diag1 = smoothstep(0.07f, 0.02f, std::abs(glyphCell - 0.5f - (v - 0.5f) * 3.0f));
            float diag2 = smoothstep(0.07f, 0.02f, std::abs(glyphCell - 0.5f + (v - 0.5f) * 3.0f));
            float bar = smoothstep(0.045f, 0.015f, std::abs(v - 0.5f));
            float runeMask = clampf(band * std::max({diag1, diag2, bar * smoothstep(0.18f, 0.25f, glyphCell) * smoothstep(0.82f, 0.75f, glyphCell)}), 0.0f, 1.0f);

            float h = 0.55f + 0.22f * macro + 0.14f * micro + 0.09f * smoothstep(0.0f, 0.18f, facets.edge);
            h -= runeMask * 0.35f;
            b.height[idx] = clampf(h, 0.0f, 1.0f);

            RGB obs = mixRGB({0.07f, 0.07f, 0.10f}, {0.18f, 0.16f, 0.22f}, macro * 0.6f + micro * 0.4f);
            b.setAlbedo(idx, mixRGB(obs, {0.22f, 0.06f, 0.04f}, runeMask));
            b.setEmissive(idx, RGB{1.0f, 0.28f, 0.08f} * runeMask);

            b.roughness[idx] = clampf(lerpf(0.36f + 0.24f * (1.0f - micro), 0.22f, runeMask), 0.18f, 0.85f);
            b.ao[idx] = clampf(lerpf(0.70f, 1.0f, smoothstep(0.0f, 0.12f, facets.edge)) * lerpf(1.0f, 0.5f, runeMask), 0.3f, 1.0f);
        }
    }
    savePBR(outDir + "/obsidian_rune", b, 3.0f);
}

static void genForgedIron(const std::string& outDir) {
    PBRBuffers b;
    for (int y = 0; y < TEX_SIZE; ++y) {
        float v = static_cast<float>(y) / TEX_SIZE;
        for (int x = 0; x < TEX_SIZE; ++x) {
            float u = static_cast<float>(x) / TEX_SIZE;
            int idx = y * TEX_SIZE + x;

            VoronoiResult hammer = voronoi(u, v, 18, 907u);
            float brushed = fbm(u * 0.4f, v * 2.5f, 16, 3, 919u);
            float rustField = fbm(u, v, 8, 4, 937u);
            float rust = smoothstep(0.60f, 0.78f, rustField);

            b.height[idx] = clampf(0.55f + 0.22f * hammer.f1 + 0.12f * brushed - 0.15f * rust, 0.0f, 1.0f);

            RGB iron = mixRGB({0.16f, 0.16f, 0.19f}, {0.34f, 0.34f, 0.39f}, brushed * 0.6f + hammer.f1 * 0.4f);
            RGB rustCol = mixRGB({0.26f, 0.11f, 0.06f}, {0.42f, 0.18f, 0.08f}, brushed);
            b.setAlbedo(idx, mixRGB(iron, rustCol, rust * 0.72f));

            b.roughness[idx] = clampf(lerpf(0.32f + 0.18f * (1.0f - brushed), 0.88f, rust), 0.22f, 0.95f);
            b.ao[idx] = clampf(0.75f + 0.25f * smoothstep(0.0f, 0.2f, hammer.edge), 0.5f, 1.0f);
        }
    }
    savePBR(outDir + "/forged_iron", b, 2.2f);
}

static void genMagmaLava(const std::string& outDir) {
    PBRBuffers b;
    b.hasEmissive = true;
    for (int y = 0; y < TEX_SIZE; ++y) {
        float v = static_cast<float>(y) / TEX_SIZE;
        for (int x = 0; x < TEX_SIZE; ++x) {
            float u = static_cast<float>(x) / TEX_SIZE;
            int idx = y * TEX_SIZE + x;

            float warpX = (fbm(u, v, 6, 3, 1009u) - 0.5f) * 0.08f;
            float warpY = (fbm(u, v, 6, 3, 1021u) - 0.5f) * 0.08f;
            VoronoiResult plates = voronoi(u + warpX, v + warpY, 7, 1033u);
            float detail = fbm(u, v, 24, 4, 1049u);

            float fissure = 1.0f - smoothstep(0.02f, 0.22f, plates.edge);
            float heat = clampf(fissure * 0.88f + detail * 0.32f, 0.0f, 1.0f);

            b.height[idx] = clampf(lerpf(0.78f + 0.18f * detail, 0.18f, fissure), 0.0f, 1.0f);
            RGB crust = mixRGB({0.07f, 0.04f, 0.04f}, {0.16f, 0.09f, 0.08f}, detail);
            RGB magma = mixRGB({0.82f, 0.14f, 0.02f}, {1.0f, 0.68f, 0.12f}, smoothstep(0.32f, 0.78f, heat));
            magma = mixRGB(magma, {1.0f, 0.96f, 0.62f}, smoothstep(0.76f, 0.96f, heat));

            b.setAlbedo(idx, mixRGB(crust, magma * 0.35f, fissure));
            b.setEmissive(idx, magma * smoothstep(0.24f, 0.88f, heat));
            b.roughness[idx] = clampf(lerpf(0.86f, 0.25f, fissure), 0.2f, 0.95f);
            b.ao[idx] = clampf(lerpf(0.85f, 1.0f, fissure), 0.5f, 1.0f);
        }
    }
    savePBR(outDir + "/magma_lava", b, 3.2f);
}

int main(int argc, char** argv) {
    std::string outDir = (argc > 1) ? argv[1] : "godot/assets/textures";
    std::printf("Generating 1024x1024 PBR texture sets into %s...\n", outDir.c_str());
    genStoneBrick(outDir);
    genFlagstone(outDir);
    genMossStone(outDir);
    genObsidianRune(outDir);
    genForgedIron(outDir);
    genMagmaLava(outDir);
    std::printf("Done.\n");
    return 0;
}
