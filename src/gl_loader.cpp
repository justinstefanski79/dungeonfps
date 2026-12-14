#include "gl_loader.h"
#include <GL/glx.h>
#include <cstdio>

namespace dfps {

GLFuncs gl;

template <typename T>
static bool loadProc(T& fn, const char* name) {
    fn = reinterpret_cast<T>(glXGetProcAddressARB(reinterpret_cast<const GLubyte*>(name)));
    if (!fn) {
        std::fprintf(stderr, "Failed to load GL function: %s\n", name);
        return false;
    }
    return true;
}

bool loadGLFunctions() {
    bool ok = true;
    ok &= loadProc(gl.GenVertexArrays, "glGenVertexArrays");
    ok &= loadProc(gl.DeleteVertexArrays, "glDeleteVertexArrays");
    ok &= loadProc(gl.BindVertexArray, "glBindVertexArray");

    ok &= loadProc(gl.GenBuffers, "glGenBuffers");
    ok &= loadProc(gl.DeleteBuffers, "glDeleteBuffers");
    ok &= loadProc(gl.BindBuffer, "glBindBuffer");
    ok &= loadProc(gl.BufferData, "glBufferData");
    ok &= loadProc(gl.BufferSubData, "glBufferSubData");

    ok &= loadProc(gl.EnableVertexAttribArray, "glEnableVertexAttribArray");
    ok &= loadProc(gl.VertexAttribPointer, "glVertexAttribPointer");
    ok &= loadProc(gl.VertexAttribDivisor, "glVertexAttribDivisor");
    ok &= loadProc(gl.DrawArraysInstanced, "glDrawArraysInstanced");

    ok &= loadProc(gl.CreateShader, "glCreateShader");
    ok &= loadProc(gl.DeleteShader, "glDeleteShader");
    ok &= loadProc(gl.ShaderSource, "glShaderSource");
    ok &= loadProc(gl.CompileShader, "glCompileShader");
    ok &= loadProc(gl.GetShaderiv, "glGetShaderiv");
    ok &= loadProc(gl.GetShaderInfoLog, "glGetShaderInfoLog");

    ok &= loadProc(gl.CreateProgram, "glCreateProgram");
    ok &= loadProc(gl.DeleteProgram, "glDeleteProgram");
    ok &= loadProc(gl.AttachShader, "glAttachShader");
    ok &= loadProc(gl.LinkProgram, "glLinkProgram");
    ok &= loadProc(gl.GetProgramiv, "glGetProgramiv");
    ok &= loadProc(gl.GetProgramInfoLog, "glGetProgramInfoLog");
    ok &= loadProc(gl.UseProgram, "glUseProgram");

    ok &= loadProc(gl.GetUniformLocation, "glGetUniformLocation");
    ok &= loadProc(gl.Uniform1i, "glUniform1i");
    ok &= loadProc(gl.Uniform1f, "glUniform1f");
    ok &= loadProc(gl.Uniform2f, "glUniform2f");
    ok &= loadProc(gl.Uniform3f, "glUniform3f");
    ok &= loadProc(gl.Uniform4f, "glUniform4f");
    ok &= loadProc(gl.Uniform3fv, "glUniform3fv");
    ok &= loadProc(gl.Uniform4fv, "glUniform4fv");
    ok &= loadProc(gl.UniformMatrix4fv, "glUniformMatrix4fv");

    ok &= loadProc(gl.GenFramebuffers, "glGenFramebuffers");
    ok &= loadProc(gl.DeleteFramebuffers, "glDeleteFramebuffers");
    ok &= loadProc(gl.BindFramebuffer, "glBindFramebuffer");
    ok &= loadProc(gl.FramebufferTexture2D, "glFramebufferTexture2D");
    ok &= loadProc(gl.CheckFramebufferStatus, "glCheckFramebufferStatus");

    ok &= loadProc(gl.GenRenderbuffers, "glGenRenderbuffers");
    ok &= loadProc(gl.DeleteRenderbuffers, "glDeleteRenderbuffers");
    ok &= loadProc(gl.BindRenderbuffer, "glBindRenderbuffer");
    ok &= loadProc(gl.RenderbufferStorage, "glRenderbufferStorage");
    ok &= loadProc(gl.FramebufferRenderbuffer, "glFramebufferRenderbuffer");

    ok &= loadProc(gl.ActiveTexture, "glActiveTexture");
    ok &= loadProc(gl.GenerateMipmap, "glGenerateMipmap");
    return ok;
}

} // namespace dfps
