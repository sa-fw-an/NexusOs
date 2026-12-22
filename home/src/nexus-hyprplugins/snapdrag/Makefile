CXXFLAGS ?= -O2
CXXFLAGS += -shared -fPIC -std=c++2b -Wno-c++11-narrowing --no-gnu-unique
INCLUDES = `pkg-config --cflags pixman-1 libdrm hyprland libinput libudev wayland-server xkbcommon`
all: snapdrag.so
snapdrag.so: main.cpp
	$(CXX) $(CXXFLAGS) $(INCLUDES) $^ -o $@
install: snapdrag.so
	install -Dm755 snapdrag.so $(HOME)/.local/lib/hypr/libsnapdrag.so
