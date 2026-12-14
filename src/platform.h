#pragma once

#include <cstdint>

namespace dfps {

enum class Key : uint8_t {
    W = 0, A, S, D,
    Space, Shift,
    E, R, Tab, Escape, Enter,
    Num1, Num2, Num3, Num4,
    Up, Down, Left, Right,
    Count
};

struct InputState {
    bool keys[static_cast<int>(Key::Count)] = {};
    bool keysPressed[static_cast<int>(Key::Count)] = {};
    bool mouseLeft = false;
    bool mouseLeftPressed = false;
    bool mouseRight = false;
    bool mouseRightPressed = false;
    float mouseDX = 0.0f;
    float mouseDY = 0.0f;
    int wheelDelta = 0;

    void clearFrameDeltas() {
        for (int i = 0; i < static_cast<int>(Key::Count); ++i) keysPressed[i] = false;
        mouseLeftPressed = false;
        mouseRightPressed = false;
        mouseDX = 0.0f;
        mouseDY = 0.0f;
        wheelDelta = 0;
    }

    bool down(Key k) const { return keys[static_cast<int>(k)]; }
    bool pressed(Key k) const { return keysPressed[static_cast<int>(k)]; }
};

class Platform {
public:
    Platform();
    ~Platform();

    bool init(int width, int height, const char* title, bool offscreen = false);
    void shutdown();

    void pollEvents(InputState& input);
    void swapBuffers();
    void setMouseCaptured(bool captured);
    bool isMouseCaptured() const { return mouseCaptured_; }
    bool shouldQuit() const { return shouldQuit_; }
    void requestQuit() { shouldQuit_ = true; }

    int width() const { return width_; }
    int height() const { return height_; }
    double getTimeSeconds() const;

private:
    struct Impl;
    Impl* impl_ = nullptr;
    int width_ = 1280;
    int height_ = 720;
    bool offscreen_ = false;
    bool mouseCaptured_ = false;
    bool shouldQuit_ = false;
};

} // namespace dfps
