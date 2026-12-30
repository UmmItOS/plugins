// cage 0.3.1 offers xdg_wm_base 5, Hyprland 0.57 needs 6. wlroots 0.20 supports 6, so ask it for that.
#define _GNU_SOURCE
#include <dlfcn.h>
#include <stdint.h>

void* wlr_xdg_shell_create(void* display, uint32_t version) {
    void* (*real)(void*, uint32_t) = dlsym(RTLD_NEXT, "wlr_xdg_shell_create");
    return real(display, version < 6 ? 6 : version);
}
