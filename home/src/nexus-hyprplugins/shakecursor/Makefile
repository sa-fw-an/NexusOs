# The object files are removed before and after a build: nexus-update removes only the .so when it builds for a new
# Hyprland, and make would link the old ones again
JOBS ?= 2
CXXFLAGS ?= -O2
CXXFLAGS += -fPIC -std=c++26 --no-gnu-unique
INCLUDES = `pkg-config --cflags pixman-1 libdrm hyprland libinput libudev wayland-server xkbcommon xcursor | sed 's,-I\([^ ]*/hyprland\)\( \|$$\),-I\1 -I\1/src ,g'` `pkg-config --print-requires hyprland | grep -q lua || pkg-config --cflags lua5.4 2>/dev/null`
SRC = $(wildcard src/*.cpp src/*/*.cpp src/*/*/*.cpp)
OBJ = $(SRC:src/%.cpp=out/%.o)
HDR = $(wildcard src/*.hpp src/*/*.hpp src/*/*/*.hpp)

all: shakecursor.so
# -z now: a function that Hyprland no longer has is an error at loading, not a crash later
shakecursor.so: $(SRC) $(HDR)
	rm -rf out
	+$(MAKE) --no-print-directory -j$(JOBS) $(OBJ)
	$(CXX) -shared $(CXXFLAGS) $(OBJ) -o $@ $(LDFLAGS) -Wl,-z,now -lXcursor
	rm -rf out
out/%.o: src/%.cpp
	@mkdir -p $(@D)
	$(CXX) $(CXXFLAGS) $(INCLUDES) -c $< -o $@
install: shakecursor.so
	install -Dm755 shakecursor.so $(HOME)/.local/lib/hypr/libshakecursor.so
	rm -f $(HOME)/.local/lib/hypr/.shakecursor-loading
clean:
	rm -rf out shakecursor.so

.PHONY: all install clean
