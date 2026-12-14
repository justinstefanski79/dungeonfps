#include "audio.h"
#include "math.h"

#include <dlfcn.h>
#include <thread>
#include <mutex>
#include <atomic>
#include <cmath>
#include <cstdint>
#include <algorithm>
#include <cstdio>
#include <cstring>

namespace dfps {

// Minimal PulseAudio simple ABI definitions (zero external header dependency)
struct pa_simple;
enum pa_stream_direction_t { PA_STREAM_PLAYBACK = 1 };
enum pa_sample_format_t { PA_SAMPLE_S16LE = 3 };

struct pa_sample_spec {
    pa_sample_format_t format;
    uint32_t rate;
    uint8_t channels;
};

struct pa_buffer_attr {
    uint32_t maxlength;
    uint32_t tlength;
    uint32_t prebuf;
    uint32_t minreq;
    uint32_t fragsize;
};

using pa_simple_new_fn = pa_simple* (*)(const char*, const char*, pa_stream_direction_t,
                                        const char*, const char*, const pa_sample_spec*,
                                        const void*, const pa_buffer_attr*, int*);
using pa_simple_write_fn = int (*)(pa_simple*, const void*, size_t, int*);
using pa_simple_free_fn = void (*)(pa_simple*);

constexpr int SAMPLE_RATE = 44100;
constexpr int MAX_VOICES = 32;

// 2-pole Chamberlin State-Variable Filter (simultaneous LP / BP / HP)
struct SVF {
    float lp = 0.0f;
    float bp = 0.0f;
    float hp = 0.0f;

    void reset() { lp = bp = hp = 0.0f; }

    void process(float in, float cutoffHz, float q) {
        float f = clampf(2.0f * std::sin(PI * clampf(cutoffHz, 20.0f, 16000.0f) / SAMPLE_RATE), 0.002f, 1.45f);
        float damp = clampf(1.0f / std::max(q, 0.5f), 0.08f, 2.0f);
        hp = in - lp - damp * bp;
        bp += f * hp;
        lp += f * bp;
        // Safety clamp against denormals/divergence
        lp = clampf(lp, -8.0f, 8.0f);
        bp = clampf(bp, -8.0f, 8.0f);
    }
};

// Lightweight Schroeder-style stereo cavern reverb (4 damped combs + 2 allpasses per channel)
struct CavernReverb {
    static constexpr int C0L = 1116, C1L = 1188, C2L = 1277, C3L = 1356;
    static constexpr int C0R = 1139, C1R = 1211, C2R = 1300, C3R = 1379;
    static constexpr int A0L = 225,  A1L = 556;
    static constexpr int A0R = 248,  A1R = 579;

    float c0L[C0L]{}, c1L[C1L]{}, c2L[C2L]{}, c3L[C3L]{};
    float c0R[C0R]{}, c1R[C1R]{}, c2R[C2R]{}, c3R[C3R]{};
    float a0L[A0L]{}, a1L[A1L]{};
    float a0R[A0R]{}, a1R[A1R]{};
    float f0L = 0, f1L = 0, f2L = 0, f3L = 0;
    float f0R = 0, f1R = 0, f2R = 0, f3R = 0;
    int ic0L = 0, ic1L = 0, ic2L = 0, ic3L = 0;
    int ic0R = 0, ic1R = 0, ic2R = 0, ic3R = 0;
    int ia0L = 0, ia1L = 0, ia0R = 0, ia1R = 0;

    static inline float combStep(float in, float* buf, int len, int& idx, float& lp, float fb, float damp) {
        float out = buf[idx];
        lp = out * (1.0f - damp) + lp * damp;
        buf[idx] = in + lp * fb;
        if (++idx >= len) idx = 0;
        return out;
    }

    static inline float allpassStep(float in, float* buf, int len, int& idx) {
        float b = buf[idx];
        float out = -in + b;
        buf[idx] = in + b * 0.5f;
        if (++idx >= len) idx = 0;
        return out;
    }

    void process(float inL, float inR, float& outL, float& outR) {
        constexpr float fb = 0.78f;
        constexpr float damp = 0.36f;
        float mono = (inL + inR) * 0.35f;
        float sL = combStep(mono, c0L, C0L, ic0L, f0L, fb, damp)
                 + combStep(mono, c1L, C1L, ic1L, f1L, fb, damp)
                 + combStep(mono, c2L, C2L, ic2L, f2L, fb, damp)
                 + combStep(mono, c3L, C3L, ic3L, f3L, fb, damp);
        float sR = combStep(mono, c0R, C0R, ic0R, f0R, fb, damp)
                 + combStep(mono, c1R, C1R, ic1R, f1R, fb, damp)
                 + combStep(mono, c2R, C2R, ic2R, f2R, fb, damp)
                 + combStep(mono, c3R, C3R, ic3R, f3R, fb, damp);
        sL = allpassStep(sL * 0.25f, a0L, A0L, ia0L);
        sL = allpassStep(sL, a1L, A1L, ia1L);
        sR = allpassStep(sR * 0.25f, a0R, A0R, ia0R);
        sR = allpassStep(sR, a1R, A1R, ia1R);
        outL = sL;
        outR = sR;
    }
};

struct Voice {
    bool active = false;
    SoundId id = SoundId::Footstep;
    float time = 0.0f;
    float duration = 0.25f;
    float volume = 1.0f;
    float pitch = 1.0f;
    float pan = 0.0f;
    float reverbSend = 0.35f;
    float phase[4] = {0.0f, 0.0f, 0.0f, 0.0f};
    SVF svf1;
    SVF svf2;
    uint32_t seed = 1u;
};

struct AudioEngine::Impl {
    void* libHandle = nullptr;
    pa_simple* pa = nullptr;
    pa_simple_new_fn fnNew = nullptr;
    pa_simple_write_fn fnWrite = nullptr;
    pa_simple_free_fn fnFree = nullptr;

    std::thread thread;
    std::atomic<bool> running{false};
    std::mutex voiceMtx;
    Voice voices[MAX_VOICES];
    CavernReverb reverb;

    uint32_t rngState = 0xA0D10555u;
    float ambTime = 0.0f;
    float ambPhase1 = 0.0f;
    float ambPhase2 = 0.0f;
    float brownL = 0.0f;
    float brownR = 0.0f;
    SVF ambWindL;
    SVF ambWindR;
    // Occasional distant cavern water drip
    float dripTimer = 2.8f;
    float dripTime = 1.0f;
    float dripFreq = 1100.0f;
    float dripPan = 0.0f;
    float dripPhase = 0.0f;

    float nextNoise() {
        uint32_t x = rngState;
        x ^= x << 13; x ^= x >> 17; x ^= x << 5;
        rngState = x;
        return static_cast<float>(static_cast<int32_t>(x)) / 2147483648.0f;
    }

    static inline float voiceNoise(Voice& v) {
        uint32_t x = v.seed;
        x ^= x << 13; x ^= x >> 17; x ^= x << 5;
        v.seed = x;
        return static_cast<float>(static_cast<int32_t>(x)) / 2147483648.0f;
    }

    static inline float stepSin(float& ph, float freq, float dt) {
        ph += TWO_PI * freq * dt;
        if (ph > TWO_PI) ph -= TWO_PI * std::floor(ph / TWO_PI);
        return std::sin(ph);
    }

    static inline float stepSaw(float& ph, float freq, float dt) {
        ph += freq * dt;
        ph -= std::floor(ph);
        return ph * 2.0f - 1.0f;
    }

    float evalVoice(Voice& v, float dt) {
        float t = v.time;
        float norm = clampf(t / v.duration, 0.0f, 1.0f);
        float env = 1.0f - norm;
        float n = voiceNoise(v);
        float p = v.pitch;
        float sample = 0.0f;

        switch (v.id) {
            case SoundId::MaceSwing: {
                // Heavy steel air-whoosh sweeping bandpass
                float sweep = 210.0f + 560.0f * std::sin(norm * PI);
                v.svf1.process(n, sweep * p, 2.2f);
                sample = v.svf1.bp * std::sin(norm * PI) * 0.95f;
                break;
            }
            case SoundId::MaceHit: {
                // Meaty low thud + 3-partial forged steel clang + bone crunch
                float thud = stepSin(v.phase[0], lerpf(130.0f, 44.0f, norm) * p, dt) * std::exp(-t * 16.0f);
                float clang = (stepSin(v.phase[1], 410.0f * p, dt) * 0.45f +
                               stepSin(v.phase[2], 952.0f * p, dt) * 0.30f +
                               stepSin(v.phase[3], 1588.0f * p, dt) * 0.18f) * std::exp(-t * 13.0f);
                v.svf1.process(n, lerpf(1900.0f, 520.0f, norm), 1.4f);
                float crunch = v.svf1.bp * std::exp(-t * 22.0f);
                sample = thud * 0.85f + clang * 0.42f + crunch * 0.72f;
                break;
            }
            case SoundId::ShotgunBlast: {
                // 3-layer realistic black-powder / twin-barrel blast:
                // 1) Saturated sub-bass chest thump
                float subFreq = (32.0f + 78.0f * std::exp(-t * 28.0f)) * p;
                float punch = std::tanh(stepSin(v.phase[0], subFreq, dt) * 1.8f) * std::exp(-t * 11.0f);
                // 2) Crisp 14 ms supersonic crack transient
                v.svf2.process(n, 3200.0f, 1.0f);
                float crack = v.svf2.hp * std::exp(-t * 85.0f);
                // 3) Resonant sweeping gunpowder boom
                v.svf1.process(n, lerpf(1850.0f, 190.0f, std::pow(norm, 0.55f)), 1.3f);
                float boom = (v.svf1.lp * 0.75f + v.svf1.bp * 0.65f) * std::exp(-t * 6.8f);
                sample = punch * 0.85f + crack * 0.85f + boom * 1.15f;
                break;
            }
            case SoundId::ShotgunReload: {
                // 3-stage mechanical Foley: break latch, twin shell insert, steel lock-up
                float s1 = 0.0f, s2 = 0.0f, s3 = 0.0f;
                if (t < 0.06f) {
                    v.svf1.process(n, 2400.0f, 3.2f);
                    s1 = v.svf1.bp * std::exp(-t * 75.0f) * 0.7f;
                } else if (t >= 0.14f && t < 0.24f) {
                    float dt2 = t - 0.14f;
                    v.svf1.process(n, 720.0f, 2.0f);
                    s2 = (v.svf1.bp + stepSin(v.phase[0], 190.0f, dt) * 0.35f) * std::exp(-dt2 * 42.0f) * 0.65f;
                } else if (t >= 0.32f && t < 0.44f) {
                    float dt3 = t - 0.32f;
                    v.svf2.process(n, 1850.0f, 4.0f);
                    float clack = stepSin(v.phase[1], 1120.0f, dt) * 0.3f + v.svf2.bp * 0.8f;
                    s3 = clack * std::exp(-dt3 * 48.0f) * 0.85f;
                }
                sample = s1 + s2 + s3;
                break;
            }
            case SoundId::CrossbowFire: {
                // Mechanical trigger snap + damped taut bowstring twang + fiery whoosh
                float latch = n * std::exp(-t * 140.0f) * 0.55f;
                float twang = (stepSaw(v.phase[0], 175.0f * p, dt) * 0.5f +
                               stepSin(v.phase[1], 352.0f * p, dt) * 0.35f) * std::exp(-t * 24.0f);
                v.svf1.process(twang, lerpf(1600.0f, 380.0f, norm), 2.5f);
                v.svf2.process(n, lerpf(2800.0f, 900.0f, norm), 1.6f);
                float fireWhoosh = v.svf2.bp * std::exp(-t * 16.0f) * 0.55f;
                sample = latch + v.svf1.lp * 0.8f + fireWhoosh;
                break;
            }
            case SoundId::MortarFire: {
                // Heavy bronze cannon thump + resonant metallic tube + arcane hum
                float thump = std::tanh(stepSin(v.phase[0], lerpf(155.0f, 42.0f, std::pow(norm, 0.5f)) * p, dt) * 1.5f)
                            * std::exp(-t * 6.5f);
                float hum = (stepSin(v.phase[1], 220.0f * p, dt) + 0.5f * stepSin(v.phase[2], 330.0f * p, dt))
                          * std::exp(-t * 5.2f) * 0.25f;
                v.svf1.process(n, lerpf(950.0f, 180.0f, norm), 1.5f);
                sample = thump * 0.88f + v.svf1.lp * std::exp(-t * 7.5f) * 0.72f + hum;
                break;
            }
            case SoundId::Explosion: {
                // Layered shockwave sub-drop + rumbling debris + high shrapnel crackle
                float sub = std::tanh(stepSin(v.phase[0], lerpf(82.0f, 24.0f, std::pow(norm, 0.6f)) * p, dt) * 1.7f)
                          * std::exp(-t * 3.8f);
                v.svf1.process(n, lerpf(900.0f, 110.0f, std::pow(norm, 0.45f)), 1.2f);
                float rumble = v.svf1.lp * std::exp(-t * 2.9f) * 1.35f;
                v.svf2.process(n, 2600.0f, 1.4f);
                float crackle = v.svf2.hp * std::exp(-t * 18.0f) * 0.7f;
                sample = sub * 0.85f + rumble + crackle;
                break;
            }
            case SoundId::Footstep: {
                // Stone floor heel tap + fine gravel grit
                v.svf1.process(n, 340.0f * p, 2.1f);
                v.svf2.process(n, 2400.0f * p, 1.4f);
                float heel = v.svf1.bp * std::exp(-t * 48.0f);
                float grit = v.svf2.hp * std::exp(-t * 65.0f) * 0.28f;
                sample = (heel * 0.95f + grit) * 0.85f;
                break;
            }
            case SoundId::Dash: {
                // Swift cloak/air rush with dual bandpass sweep
                v.svf1.process(n, lerpf(320.0f, 1450.0f, std::sin(norm * PI)) * p, 1.8f);
                v.svf2.process(n, 180.0f, 1.0f);
                sample = (v.svf1.bp * 0.75f + v.svf2.lp * 0.35f) * std::sin(norm * PI);
                break;
            }
            case SoundId::Jump: {
                // Boot push-off scuff + subtle cloth rustle (no cartoon sine boing)
                v.svf1.process(n, lerpf(420.0f, 920.0f, norm) * p, 1.8f);
                float thud = stepSin(v.phase[0], lerpf(115.0f, 68.0f, norm) * p, dt) * std::exp(-t * 36.0f);
                sample = (v.svf1.bp * std::exp(-t * 24.0f) * 0.55f + thud * 0.32f);
                break;
            }
            case SoundId::Pickup: {
                // Realistic supply Foley: leather/metal clink + warm crystalline harmonic glint
                v.svf1.process(n, 1400.0f * p, 2.5f);
                float clink = v.svf1.bp * std::exp(-t * 55.0f) * 0.45f;
                float bell = (stepSin(v.phase[0], 587.3f * p, dt) * 0.5f +
                              stepSin(v.phase[1], 1174.6f * p, dt) * 0.25f +
                              stepSin(v.phase[2], 1760.0f * p, dt) * 0.12f) * std::exp(-t * 14.0f);
                sample = clink + bell * 0.38f;
                break;
            }
            case SoundId::KeyPickup: {
                // Heavy forged iron key jingle (inharmonic metallic bell partials + dark fifth)
                float m1 = stepSin(v.phase[0], 880.0f * p, dt) * std::exp(-t * 7.0f);
                float m2 = stepSin(v.phase[1], 1318.5f * p, dt) * std::exp(-t * 8.5f);
                float m3 = stepSin(v.phase[2], 2349.3f * p, dt) * std::exp(-t * 11.0f);
                float m4 = (t > 0.11f) ? stepSin(v.phase[3], 1760.0f * p, dt) * std::exp(-(t - 0.11f) * 6.5f) : 0.0f;
                v.svf1.process(n, 3400.0f, 3.0f);
                float jingle = v.svf1.bp * std::exp(-t * 28.0f) * 0.35f;
                sample = (m1 * 0.30f + m2 * 0.28f + m3 * 0.18f + m4 * 0.28f + jingle);
                break;
            }
            case SoundId::GateOpen:
            case SoundId::SecretOpen: {
                // Grinding stone slab / heavy iron portcullis chains
                float grind = stepSaw(v.phase[0], 52.0f * p, dt) * 0.45f + n * 0.85f;
                v.svf1.process(grind, (v.id == SoundId::GateOpen) ? 260.0f : 190.0f, 2.2f);
                v.svf2.process(n, (v.id == SoundId::GateOpen) ? 1450.0f : 640.0f, 3.5f);
                float rattle = v.svf2.bp * (0.4f + 0.6f * std::abs(std::sin(t * 19.0f))) * 0.35f;
                sample = (v.svf1.lp * 1.1f + rattle) * std::sin(norm * PI);
                break;
            }
            case SoundId::PlayerHurt: {
                // Low visceral impact + breathy grunt
                float thud = std::tanh(stepSin(v.phase[0], lerpf(135.0f, 55.0f, norm), dt) * 1.5f) * std::exp(-t * 12.0f);
                v.svf1.process(n, 480.0f, 2.0f);
                sample = thud * 0.65f + v.svf1.bp * env * 0.45f;
                break;
            }
            case SoundId::EnemyHit: {
                // Wet flesh/bone impact thwack
                float thump = stepSin(v.phase[0], lerpf(190.0f, 68.0f, norm) * p, dt) * std::exp(-t * 24.0f);
                v.svf1.process(n, lerpf(1600.0f, 420.0f, norm) * p, 1.5f);
                sample = thump * 0.55f + v.svf1.bp * std::exp(-t * 26.0f) * 0.65f;
                break;
            }
            case SoundId::EnemyDeath: {
                // Guttural collapse + dual formant dying rasp + bone clatter
                float f0 = lerpf(135.0f, 44.0f, norm) * p;
                float glottal = stepSaw(v.phase[0], f0 * (1.0f + 0.12f * std::sin(t * 34.0f)), dt);
                v.svf1.process(glottal + n * 0.5f, lerpf(480.0f, 220.0f, norm), 3.0f);
                v.svf2.process(n, 1350.0f, 2.0f);
                sample = (v.svf1.bp * 0.85f + v.svf2.bp * std::exp(-t * 12.0f) * 0.45f) * env;
                break;
            }
            case SoundId::EnemyGrowl:
            case SoundId::BossRoar: {
                // Realistic guttural monster vocalization: FM-roughened glottal sawtooth
                // routed through dual vocal formant bandpass filters + breathy hiss
                bool isBoss = (v.id == SoundId::BossRoar);
                float baseF = (isBoss ? 54.0f : 92.0f) * p * lerpf(1.12f, 0.76f, norm);
                float fm = 1.0f + (isBoss ? 0.24f : 0.16f) * std::sin(t * (isBoss ? 22.0f : 36.0f));
                float glottal = std::tanh(stepSaw(v.phase[0], baseF * fm, dt) * 1.4f) + n * 0.35f;
                float f1 = isBoss ? lerpf(260.0f, 170.0f, norm) : lerpf(420.0f, 280.0f, norm);
                float f2 = isBoss ? lerpf(680.0f, 420.0f, norm) : lerpf(1050.0f, 720.0f, norm);
                v.svf1.process(glottal, f1, 3.4f);
                v.svf2.process(glottal, f2, 3.0f);
                float vocal = (v.svf1.bp * 0.85f + v.svf2.bp * 0.55f);
                float sub = isBoss ? stepSin(v.phase[1], baseF * 0.5f, dt) * 0.35f : 0.0f;
                sample = (vocal + sub) * std::sin(norm * PI);
                break;
            }
            case SoundId::EnemyTelegraph: {
                // Tense metallic draw / dark energy charge hiss (no retro upward sine beep)
                float raw = stepSaw(v.phase[0], lerpf(110.0f, 210.0f, norm) * p, dt) * 0.35f + n * 0.75f;
                v.svf1.process(raw, lerpf(650.0f, 1850.0f, norm) * p, 3.2f);
                sample = v.svf1.bp * std::sin(norm * PI) * 0.52f;
                break;
            }
        }
        return sample * v.volume;
    }

    void audioLoop() {
        constexpr int FRAMES = 512;
        int16_t buf[FRAMES * 2];
        constexpr float dt = 1.0f / SAMPLE_RATE;

        while (running.load(std::memory_order_relaxed)) {
            std::lock_guard<std::mutex> lock(voiceMtx);
            for (int i = 0; i < FRAMES; ++i) {
                ambTime += dt;
                // Stereo-decorrelated dark cavern airflow + low subterranean drone
                float nL = nextNoise();
                float nR = nextNoise();
                brownL = clampf(brownL * 0.992f + nL * 0.045f, -0.8f, 0.8f);
                brownR = clampf(brownR * 0.992f + nR * 0.045f, -0.8f, 0.8f);
                float windCut = 180.0f + 95.0f * std::sin(ambTime * 0.23f);
                ambWindL.process(brownL, windCut, 1.4f);
                ambWindR.process(brownR, windCut * 1.08f, 1.4f);

                ambPhase1 += TWO_PI * 48.99f * dt; // Low G1
                ambPhase2 += TWO_PI * 73.42f * dt; // D2 fifth
                if (ambPhase1 > TWO_PI) ambPhase1 -= TWO_PI;
                if (ambPhase2 > TWO_PI) ambPhase2 -= TWO_PI;
                float drone = (std::sin(ambPhase1) + 0.5f * std::sin(ambPhase2)) * 0.014f;

                float dryL = ambWindL.lp * 0.055f + drone;
                float dryR = ambWindR.lp * 0.055f + drone;
                float revInL = 0.0f;
                float revInR = 0.0f;

                // Subtle occasional echoing cavern water drip
                dripTimer -= dt;
                if (dripTimer <= 0.0f) {
                    dripTimer = 3.2f + std::abs(nextNoise()) * 6.5f;
                    dripTime = 0.0f;
                    dripFreq = 950.0f + std::abs(nextNoise()) * 750.0f;
                    dripPan = nextNoise() * 0.85f;
                    dripPhase = 0.0f;
                }
                if (dripTime < 0.075f) {
                    dripTime += dt;
                    float f = dripFreq * (1.0f + dripTime * 7.5f);
                    float d = stepSin(dripPhase, f, dt) * std::exp(-dripTime * 55.0f) * 0.065f;
                    float gL = std::cos((dripPan * 0.5f + 0.5f) * PI * 0.5f);
                    float gR = std::sin((dripPan * 0.5f + 0.5f) * PI * 0.5f);
                    dryL += d * gL * 0.4f;
                    dryR += d * gR * 0.4f;
                    revInL += d * gL * 1.4f;
                    revInR += d * gR * 1.4f;
                }

                for (int v = 0; v < MAX_VOICES; ++v) {
                    if (!voices[v].active) continue;
                    float s = evalVoice(voices[v], dt);
                    float panAngle = (clampf(voices[v].pan, -1.0f, 1.0f) * 0.5f + 0.5f) * (PI * 0.5f);
                    float gL = std::cos(panAngle);
                    float gR = std::sin(panAngle);
                    dryL += s * gL;
                    dryR += s * gR;
                    revInL += s * gL * voices[v].reverbSend;
                    revInR += s * gR * voices[v].reverbSend;

                    voices[v].time += dt;
                    if (voices[v].time >= voices[v].duration) {
                        voices[v].active = false;
                    }
                }

                float wetL = 0.0f, wetR = 0.0f;
                reverb.process(revInL, revInR, wetL, wetR);

                float outL = std::tanh((dryL + wetL * 0.28f) * 0.88f);
                float outR = std::tanh((dryR + wetR * 0.28f) * 0.88f);
                buf[i * 2 + 0] = static_cast<int16_t>(clampf(outL, -1.0f, 1.0f) * 30000.0f);
                buf[i * 2 + 1] = static_cast<int16_t>(clampf(outR, -1.0f, 1.0f) * 30000.0f);
            }

            // Release lock before blocking PulseAudio write
            voiceMtx.unlock();
            int err = 0;
            if (fnWrite(pa, buf, sizeof(buf), &err) < 0) {
                running.store(false, std::memory_order_relaxed);
                voiceMtx.lock();
                break;
            }
            voiceMtx.lock();
        }
    }
};

AudioEngine::AudioEngine() : impl_(new Impl()) {}
AudioEngine::~AudioEngine() {
    shutdown();
    delete impl_;
}

static float durationForSound(SoundId id) {
    switch (id) {
        case SoundId::MaceSwing: return 0.20f;
        case SoundId::MaceHit: return 0.26f;
        case SoundId::ShotgunBlast: return 0.44f;
        case SoundId::ShotgunReload: return 0.48f;
        case SoundId::CrossbowFire: return 0.19f;
        case SoundId::MortarFire: return 0.38f;
        case SoundId::Explosion: return 0.85f;
        case SoundId::Footstep: return 0.10f;
        case SoundId::Dash: return 0.18f;
        case SoundId::Jump: return 0.14f;
        case SoundId::Pickup: return 0.26f;
        case SoundId::KeyPickup: return 0.62f;
        case SoundId::GateOpen: return 0.92f;
        case SoundId::SecretOpen: return 0.78f;
        case SoundId::PlayerHurt: return 0.26f;
        case SoundId::EnemyHit: return 0.16f;
        case SoundId::EnemyDeath: return 0.44f;
        case SoundId::EnemyGrowl: return 0.52f;
        case SoundId::EnemyTelegraph: return 0.26f;
        case SoundId::BossRoar: return 1.05f;
    }
    return 0.2f;
}

static float reverbSendForSound(SoundId id) {
    switch (id) {
        case SoundId::ShotgunBlast: return 0.65f;
        case SoundId::Explosion: return 0.75f;
        case SoundId::BossRoar: return 0.85f;
        case SoundId::EnemyGrowl: return 0.55f;
        case SoundId::GateOpen:
        case SoundId::SecretOpen: return 0.65f;
        case SoundId::KeyPickup: return 0.55f;
        case SoundId::Footstep: return 0.25f;
        default: return 0.35f;
    }
}

bool AudioEngine::init(bool enabled) {
    if (!enabled) {
        active_ = false;
        return true;
    }

    impl_->libHandle = dlopen("libpulse-simple.so.0", RTLD_LAZY);
    if (!impl_->libHandle) {
        active_ = false;
        return false;
    }

    impl_->fnNew = reinterpret_cast<pa_simple_new_fn>(dlsym(impl_->libHandle, "pa_simple_new"));
    impl_->fnWrite = reinterpret_cast<pa_simple_write_fn>(dlsym(impl_->libHandle, "pa_simple_write"));
    impl_->fnFree = reinterpret_cast<pa_simple_free_fn>(dlsym(impl_->libHandle, "pa_simple_free"));
    if (!impl_->fnNew || !impl_->fnWrite || !impl_->fnFree) {
        shutdown();
        return false;
    }

    pa_sample_spec ss{};
    ss.format = PA_SAMPLE_S16LE;
    ss.rate = SAMPLE_RATE;
    ss.channels = 2;

    pa_buffer_attr attr{};
    attr.maxlength = static_cast<uint32_t>(-1);
    attr.tlength = 512 * 4 * 2;
    attr.prebuf = static_cast<uint32_t>(-1);
    attr.minreq = static_cast<uint32_t>(-1);
    attr.fragsize = static_cast<uint32_t>(-1);

    int err = 0;
    impl_->pa = impl_->fnNew(nullptr, "Crypts of Ash & Iron", PA_STREAM_PLAYBACK,
                             nullptr, "Game Audio", &ss, nullptr, &attr, &err);
    if (!impl_->pa) {
        shutdown();
        return false;
    }

    impl_->running.store(true);
    impl_->thread = std::thread([this]() { impl_->audioLoop(); });
    active_ = true;
    return true;
}

void AudioEngine::shutdown() {
    if (impl_->running.load()) {
        impl_->running.store(false);
        if (impl_->thread.joinable()) impl_->thread.join();
    }
    if (impl_->pa && impl_->fnFree) {
        impl_->fnFree(impl_->pa);
        impl_->pa = nullptr;
    }
    if (impl_->libHandle) {
        dlclose(impl_->libHandle);
        impl_->libHandle = nullptr;
    }
    active_ = false;
}

void AudioEngine::play(SoundId id, float volume, float pitch, float pan) {
    if (!active_) return;
    std::lock_guard<std::mutex> lock(impl_->voiceMtx);
    int slot = 0;
    float oldest = -1.0f;
    for (int i = 0; i < MAX_VOICES; ++i) {
        if (!impl_->voices[i].active) {
            slot = i;
            break;
        }
        if (impl_->voices[i].time > oldest) {
            oldest = impl_->voices[i].time;
            slot = i;
        }
    }
    Voice& v = impl_->voices[slot];
    v.active = true;
    v.id = id;
    v.time = 0.0f;
    v.duration = durationForSound(id);
    v.volume = clampf(volume, 0.0f, 1.5f);
    v.pitch = clampf(pitch, 0.5f, 2.0f);
    v.pan = clampf(pan, -1.0f, 1.0f);
    v.reverbSend = reverbSendForSound(id);
    v.phase[0] = v.phase[1] = v.phase[2] = v.phase[3] = 0.0f;
    v.svf1.reset();
    v.svf2.reset();
    impl_->rngState ^= impl_->rngState << 13;
    impl_->rngState ^= impl_->rngState >> 17;
    impl_->rngState ^= impl_->rngState << 5;
    v.seed = impl_->rngState | 1u;
}

} // namespace dfps
