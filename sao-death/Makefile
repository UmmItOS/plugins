CXXFLAGS ?= -O2
CXXFLAGS += -shared -fPIC -std=c++2b -Wall -Wextra -Wno-unused-parameter
CXXFLAGS += $(patsubst -I%,-isystem %,$(shell pkg-config --cflags pixman-1 libdrm hyprland pangocairo libinput libudev wayland-server xkbcommon))

# Without this dlclose() never unloads what g++ builds, and a reload runs the old code.
ifeq ($(CXX),g++)
CXXFLAGS += --no-gnu-unique
endif

sao-death.so: main.cpp shaders.hpp
	$(CXX) $(CXXFLAGS) main.cpp -o $@

clean:
	$(RM) sao-death.so

.PHONY: clean
