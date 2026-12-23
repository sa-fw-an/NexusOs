CXXFLAGS ?= -O2
CXXFLAGS += -shared -fPIC -std=c++2b -Wno-c++11-narrowing --no-gnu-unique
INCLUDES = `pkg-config --cflags pixman-1 libdrm hyprland libinput libudev wayland-server xkbcommon` `pkg-config --print-requires hyprland | grep -q lua || pkg-config --cflags lua5.4 2>/dev/null`
all: xdgminimize.so
xdgminimize.so: main.cpp
	$(CXX) $(CXXFLAGS) $(INCLUDES) $^ -o $@
install: xdgminimize.so
	install -Dm755 xdgminimize.so $(HOME)/.local/lib/hypr/libxdgminimize.so
