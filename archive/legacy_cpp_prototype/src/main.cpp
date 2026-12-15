#include "platform.h"
#include "game.h"
#include "renderer.h"
#include "audio.h"
#include "tests.h"

#include <cstdio>
#include <cstring>
#include <cstdlib>

int main(int argc, char** argv) {
    bool runTests = false;
    bool runSmoke = false;
    bool enableAudio = true;
    int width = 1280;
    int height = 720;

    for (int i = 1; i < argc; ++i) {
        if (std::strcmp(argv[i], "--test") == 0) {
            runTests = true;
        } else if (std::strcmp(argv[i], "--smoke") == 0) {
            runSmoke = true;
        } else if (std::strcmp(argv[i], "--nosound") == 0) {
            enableAudio = false;
        } else if (std::strcmp(argv[i], "--width") == 0 && i + 1 < argc) {
            width = std::atoi(argv[++i]);
        } else if (std::strcmp(argv[i], "--height") == 0 && i + 1 < argc) {
            height = std::atoi(argv[++i]);
        } else if (std::strcmp(argv[i], "--help") == 0 || std::strcmp(argv[i], "-h") == 0) {
            std::printf("Usage: %s [--test] [--smoke] [--nosound] [--width N] [--height N]\n", argv[0]);
            return 0;
        }
    }

    if (runTests) {
        return dfps::runSimulationTests();
    }
    if (runSmoke) {
        return dfps::runSmokeTest();
    }

    dfps::Platform platform;
    if (!platform.init(width, height, "Crypts of Ash & Iron")) {
        return 1;
    }

    dfps::AudioEngine audio;
    audio.init(enableAudio);

    dfps::Game game;
    game.init(&audio);

    dfps::Renderer renderer;
    if (!renderer.init(platform.width(), platform.height(), game.dungeon())) {
        std::fprintf(stderr, "Failed to initialize OpenGL renderer.\n");
        return 1;
    }

    dfps::InputState input;
    double prevTime = platform.getTimeSeconds();
    double accumulator = 0.0;
    constexpr double fixedDt = 1.0 / 120.0;

    while (!platform.shouldQuit()) {
        double now = platform.getTimeSeconds();
        double frameDt = now - prevTime;
        prevTime = now;
        if (frameDt > 0.1) frameDt = 0.1;

        platform.pollEvents(input);
        renderer.resize(platform.width(), platform.height());

        bool wantCapture = (game.mode() == dfps::GameMode::Playing);
        platform.setMouseCaptured(wantCapture);

        accumulator += frameDt;
        bool firstSubstep = true;
        while (accumulator >= fixedDt) {
            if (!firstSubstep) {
                input.clearFrameDeltas();
            }
            game.update(static_cast<float>(fixedDt), input);
            accumulator -= fixedDt;
            firstSubstep = false;
        }
        if (firstSubstep) {
            // Ensure single-frame input presses are still processed even on very high refresh
            game.update(static_cast<float>(frameDt), input);
            accumulator = 0.0;
        }

        renderer.renderFrame(game, 0);
        platform.swapBuffers();
    }

    renderer.shutdown();
    audio.shutdown();
    platform.shutdown();
    return 0;
}
