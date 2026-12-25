#include <epoxy/gl.h>
#include <gdk/gdkwayland.h>
#include <media_kit_video/video_output.h>

VideoOutput *petal_video_output_new(FlTextureRegistrar *registrar, FlView *view,
                                    gint64 handle,
                                    VideoOutputConfiguration config) {
  if (g_strcmp0(g_getenv("PETAL_VIDEO_SOFTWARE"), "1") == 0) {
    config.enable_hardware_acceleration = false;
  }
  auto create = [&]() {
    return video_output_new(registrar, view, handle, config);
  };
  GdkDisplay *gdk = gdk_display_get_default();
  if (!config.enable_hardware_acceleration || !GDK_IS_WAYLAND_DISPLAY(gdk) ||
      eglGetCurrentContext() != EGL_NO_CONTEXT) {
    return create();
  }

  // Method-channel calls can arrive with no current EGL context. Provide one
  // just for initialization; media_kit creates its own isolated mpv context.
  // Match FlOpenGLManager's native display. Flutter owns its lifetime.
  EGLDisplay display = eglGetPlatformDisplayEXT(
      EGL_PLATFORM_WAYLAND_EXT, gdk_wayland_display_get_wl_display(gdk),
      nullptr);
  if (display == EGL_NO_DISPLAY || !eglQueryString(display, EGL_VERSION) ||
      !epoxy_has_egl_extension(display, "EGL_KHR_image_base") ||
      !epoxy_has_egl_extension(display, "EGL_KHR_gl_texture_2D_image")) {
    return create();
  }
  const EGLint attributes[] = {EGL_RENDERABLE_TYPE,
                               EGL_OPENGL_ES2_BIT,
                               EGL_RED_SIZE,
                               8,
                               EGL_GREEN_SIZE,
                               8,
                               EGL_BLUE_SIZE,
                               8,
                               EGL_ALPHA_SIZE,
                               8,
                               EGL_NONE};
  EGLConfig chosen = nullptr;
  EGLint count = 0;
  if (!eglChooseConfig(display, attributes, &chosen, 1, &count) || count == 0) {
    return create();
  }
  const EGLenum previous_api = eglQueryAPI();
  if (!eglBindAPI(EGL_OPENGL_ES_API))
    return create();
  const EGLint version[] = {EGL_CONTEXT_CLIENT_VERSION, 2, EGL_NONE};
  EGLContext context =
      eglCreateContext(display, chosen, EGL_NO_CONTEXT, version);
  const bool current =
      context != EGL_NO_CONTEXT &&
      eglMakeCurrent(display, EGL_NO_SURFACE, EGL_NO_SURFACE, context);
  config.enable_hardware_acceleration =
      current && epoxy_has_gl_extension("GL_OES_EGL_image");
  VideoOutput *output = create();
  if (current)
    eglMakeCurrent(display, EGL_NO_SURFACE, EGL_NO_SURFACE, EGL_NO_CONTEXT);
  if (context != EGL_NO_CONTEXT)
    eglDestroyContext(display, context);
  eglBindAPI(previous_api);

  // mpv waits for the presentation deadline inside Flutter's raster thread.
  // Keep a small scheduling margin instead of queuing frames 50 ms early.
  if (output && config.enable_hardware_acceleration &&
      video_output_get_egl_context(output) != EGL_NO_CONTEXT) {
    mpv_set_option_string(reinterpret_cast<mpv_handle *>(handle),
                          "video-timing-offset", "0.003");
  }
  return output;
}
