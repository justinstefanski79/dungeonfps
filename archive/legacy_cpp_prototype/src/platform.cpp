#include "platform.h"
#include "gl_loader.h"

#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <X11/keysym.h>
#include <GL/glx.h>
#include <chrono>
#include <cstdio>
#include <cstring>

namespace dfps {

using GLXCreateContextAttribsARBProc = GLXContext (*)(Display*, GLXFBConfig, GLXContext, Bool, const int*);
using GLXSwapIntervalEXTProc = void (*)(Display*, GLXDrawable, int);

struct Platform::Impl {
    Display* display = nullptr;
    Window window = 0;
    GLXContext context = nullptr;
    Colormap colormap = 0;
    Atom wmDelete = 0;
    Cursor hiddenCursor = 0;
    bool ignoringWarp = false;
    std::chrono::steady_clock::time_point startTime;
};

Platform::Platform() : impl_(new Impl()) {
    impl_->startTime = std::chrono::steady_clock::now();
}

Platform::~Platform() {
    shutdown();
    delete impl_;
}

static bool mapKeySym(KeySym ks, Key& out) {
    switch (ks) {
        case XK_w: case XK_W: out = Key::W; return true;
        case XK_a: case XK_A: out = Key::A; return true;
        case XK_s: case XK_S: out = Key::S; return true;
        case XK_d: case XK_D: out = Key::D; return true;
        case XK_space: out = Key::Space; return true;
        case XK_Shift_L: case XK_Shift_R: out = Key::Shift; return true;
        case XK_e: case XK_E: out = Key::E; return true;
        case XK_r: case XK_R: out = Key::R; return true;
        case XK_Tab: out = Key::Tab; return true;
        case XK_Escape: out = Key::Escape; return true;
        case XK_Return: case XK_KP_Enter: out = Key::Enter; return true;
        case XK_1: out = Key::Num1; return true;
        case XK_2: out = Key::Num2; return true;
        case XK_3: out = Key::Num3; return true;
        case XK_4: out = Key::Num4; return true;
        case XK_Up: out = Key::Up; return true;
        case XK_Down: out = Key::Down; return true;
        case XK_Left: out = Key::Left; return true;
        case XK_Right: out = Key::Right; return true;
        default: return false;
    }
}

bool Platform::init(int width, int height, const char* title, bool offscreen) {
    width_ = width;
    height_ = height;
    offscreen_ = offscreen;

    impl_->display = XOpenDisplay(nullptr);
    if (!impl_->display) {
        std::fprintf(stderr, "Platform: Failed to open X11 display.\n");
        return false;
    }

    int screen = DefaultScreen(impl_->display);
    static int visualAttribs[] = {
        GLX_X_RENDERABLE, True,
        GLX_DRAWABLE_TYPE, GLX_WINDOW_BIT,
        GLX_RENDER_TYPE, GLX_RGBA_BIT,
        GLX_X_VISUAL_TYPE, GLX_TRUE_COLOR,
        GLX_RED_SIZE, 8,
        GLX_GREEN_SIZE, 8,
        GLX_BLUE_SIZE, 8,
        GLX_ALPHA_SIZE, 8,
        GLX_DEPTH_SIZE, 24,
        GLX_STENCIL_SIZE, 8,
        GLX_DOUBLEBUFFER, True,
        None
    };

    int fbCount = 0;
    GLXFBConfig* fbc = glXChooseFBConfig(impl_->display, screen, visualAttribs, &fbCount);
    if (!fbc || fbCount == 0) {
        std::fprintf(stderr, "Platform: Failed to retrieve GLX framebuffer config.\n");
        return false;
    }
    GLXFBConfig bestFbc = fbc[0];
    XFree(fbc);

    XVisualInfo* vi = glXGetVisualFromFBConfig(impl_->display, bestFbc);
    if (!vi) {
        std::fprintf(stderr, "Platform: Failed to get XVisualInfo.\n");
        return false;
    }

    Window root = RootWindow(impl_->display, vi->screen);
    impl_->colormap = XCreateColormap(impl_->display, root, vi->visual, AllocNone);

    XSetWindowAttributes swa{};
    swa.colormap = impl_->colormap;
    swa.background_pixmap = None;
    swa.border_pixel = 0;
    swa.event_mask = StructureNotifyMask | ExposureMask | KeyPressMask | KeyReleaseMask |
                     ButtonPressMask | ButtonReleaseMask | PointerMotionMask | FocusChangeMask;

    impl_->window = XCreateWindow(
        impl_->display, root, 0, 0,
        static_cast<unsigned int>(width_), static_cast<unsigned int>(height_),
        0, vi->depth, InputOutput, vi->visual,
        CWBorderPixel | CWColormap | CWEventMask, &swa);
    XFree(vi);

    if (!impl_->window) {
        std::fprintf(stderr, "Platform: Failed to create X11 window.\n");
        return false;
    }

    XStoreName(impl_->display, impl_->window, title);
    impl_->wmDelete = XInternAtom(impl_->display, "WM_DELETE_WINDOW", False);
    XSetWMProtocols(impl_->display, impl_->window, &impl_->wmDelete, 1);

    if (!offscreen_) {
        XMapWindow(impl_->display, impl_->window);
    }

    // Create blank cursor for mouse capture
    char blankData[1] = {0};
    Pixmap blank = XCreateBitmapFromData(impl_->display, impl_->window, blankData, 1, 1);
    XColor dummy{};
    impl_->hiddenCursor = XCreatePixmapCursor(impl_->display, blank, blank, &dummy, &dummy, 0, 0);
    XFreePixmap(impl_->display, blank);

    auto glXCreateContextAttribsARB = reinterpret_cast<GLXCreateContextAttribsARBProc>(
        glXGetProcAddressARB(reinterpret_cast<const GLubyte*>("glXCreateContextAttribsARB")));

    if (glXCreateContextAttribsARB) {
        int ctxAttribs[] = {
            GLX_CONTEXT_MAJOR_VERSION_ARB, 3,
            GLX_CONTEXT_MINOR_VERSION_ARB, 3,
            GLX_CONTEXT_PROFILE_MASK_ARB, GLX_CONTEXT_CORE_PROFILE_BIT_ARB,
            None
        };
        impl_->context = glXCreateContextAttribsARB(impl_->display, bestFbc, nullptr, True, ctxAttribs);
    }
    if (!impl_->context) {
        std::fprintf(stderr, "Platform: Failed to create OpenGL 3.3 Core context.\n");
        return false;
    }

    if (!glXMakeCurrent(impl_->display, impl_->window, impl_->context)) {
        std::fprintf(stderr, "Platform: glXMakeCurrent failed.\n");
        return false;
    }

    if (!loadGLFunctions()) {
        std::fprintf(stderr, "Platform: Failed to load OpenGL 3.3 Core functions.\n");
        return false;
    }

    if (!offscreen_) {
        auto swapIntervalEXT = reinterpret_cast<GLXSwapIntervalEXTProc>(
            glXGetProcAddressARB(reinterpret_cast<const GLubyte*>("glXSwapIntervalEXT")));
        if (swapIntervalEXT) {
            swapIntervalEXT(impl_->display, impl_->window, 1);
        }
    }

    XFlush(impl_->display);
    return true;
}

void Platform::shutdown() {
    if (!impl_ || !impl_->display) return;
    if (mouseCaptured_) setMouseCaptured(false);
    glXMakeCurrent(impl_->display, None, nullptr);
    if (impl_->context) {
        glXDestroyContext(impl_->display, impl_->context);
        impl_->context = nullptr;
    }
    if (impl_->hiddenCursor) {
        XFreeCursor(impl_->display, impl_->hiddenCursor);
        impl_->hiddenCursor = 0;
    }
    if (impl_->window) {
        XDestroyWindow(impl_->display, impl_->window);
        impl_->window = 0;
    }
    if (impl_->colormap) {
        XFreeColormap(impl_->display, impl_->colormap);
        impl_->colormap = 0;
    }
    XCloseDisplay(impl_->display);
    impl_->display = nullptr;
}

void Platform::setMouseCaptured(bool captured) {
    if (!impl_->display || offscreen_) return;
    if (captured == mouseCaptured_) return;
    mouseCaptured_ = captured;
    if (captured) {
        XGrabPointer(impl_->display, impl_->window, True,
                     ButtonPressMask | ButtonReleaseMask | PointerMotionMask,
                     GrabModeAsync, GrabModeAsync, impl_->window, impl_->hiddenCursor, CurrentTime);
        impl_->ignoringWarp = true;
        XWarpPointer(impl_->display, None, impl_->window, 0, 0, 0, 0, width_ / 2, height_ / 2);
        XFlush(impl_->display);
    } else {
        XUngrabPointer(impl_->display, CurrentTime);
        XFlush(impl_->display);
    }
}

void Platform::pollEvents(InputState& input) {
    input.clearFrameDeltas();
    if (!impl_->display || offscreen_) return;

    while (XPending(impl_->display) > 0) {
        XEvent ev;
        XNextEvent(impl_->display, &ev);

        switch (ev.type) {
            case ClientMessage:
                if (static_cast<Atom>(ev.xclient.data.l[0]) == impl_->wmDelete) {
                    shouldQuit_ = true;
                }
                break;

            case ConfigureNotify:
                if (ev.xconfigure.width > 0 && ev.xconfigure.height > 0) {
                    width_ = ev.xconfigure.width;
                    height_ = ev.xconfigure.height;
                }
                break;

            case FocusOut:
                if (mouseCaptured_) setMouseCaptured(false);
                for (int i = 0; i < static_cast<int>(Key::Count); ++i) input.keys[i] = false;
                input.mouseLeft = false;
                input.mouseRight = false;
                break;

            case KeyPress: {
                KeySym ks = XLookupKeysym(&ev.xkey, 0);
                Key k;
                if (mapKeySym(ks, k)) {
                    int idx = static_cast<int>(k);
                    if (!input.keys[idx]) input.keysPressed[idx] = true;
                    input.keys[idx] = true;
                }
                break;
            }

            case KeyRelease: {
                // Ignore X11 auto-repeat key release immediately followed by identical press
                if (XEventsQueued(impl_->display, QueuedAfterReading) > 0) {
                    XEvent nev;
                    XPeekEvent(impl_->display, &nev);
                    if (nev.type == KeyPress && nev.xkey.time == ev.xkey.time &&
                        nev.xkey.keycode == ev.xkey.keycode) {
                        break;
                    }
                }
                KeySym ks = XLookupKeysym(&ev.xkey, 0);
                Key k;
                if (mapKeySym(ks, k)) {
                    input.keys[static_cast<int>(k)] = false;
                }
                break;
            }

            case ButtonPress:
                if (ev.xbutton.button == Button1) {
                    if (!input.mouseLeft) input.mouseLeftPressed = true;
                    input.mouseLeft = true;
                } else if (ev.xbutton.button == Button3) {
                    if (!input.mouseRight) input.mouseRightPressed = true;
                    input.mouseRight = true;
                } else if (ev.xbutton.button == Button4) {
                    input.wheelDelta += 1;
                } else if (ev.xbutton.button == Button5) {
                    input.wheelDelta -= 1;
                }
                break;

            case ButtonRelease:
                if (ev.xbutton.button == Button1) input.mouseLeft = false;
                else if (ev.xbutton.button == Button3) input.mouseRight = false;
                break;

            case MotionNotify:
                if (mouseCaptured_) {
                    int cx = width_ / 2;
                    int cy = height_ / 2;
                    int dx = ev.xmotion.x - cx;
                    int dy = ev.xmotion.y - cy;
                    if (impl_->ignoringWarp && dx == 0 && dy == 0) {
                        impl_->ignoringWarp = false;
                        break;
                    }
                    impl_->ignoringWarp = false;
                    if (dx != 0 || dy != 0) {
                        input.mouseDX += static_cast<float>(dx);
                        input.mouseDY += static_cast<float>(dy);
                        impl_->ignoringWarp = true;
                        XWarpPointer(impl_->display, None, impl_->window, 0, 0, 0, 0, cx, cy);
                    }
                }
                break;

            default:
                break;
        }
    }
}

void Platform::swapBuffers() {
    if (impl_->display && impl_->window && !offscreen_) {
        glXSwapBuffers(impl_->display, impl_->window);
    }
}

double Platform::getTimeSeconds() const {
    auto now = std::chrono::steady_clock::now();
    return std::chrono::duration<double>(now - impl_->startTime).count();
}

} // namespace dfps
