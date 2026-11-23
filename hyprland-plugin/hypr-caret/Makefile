# Builds hypr-caret.so against the installed Hyprland headers.
# Rebuild after every Hyprland update: plugins must match the running version.

CXX      ?= g++
CXXFLAGS ?= -O2
PKGS      = pixman-1 libdrm hyprland pangocairo libinput libudev wayland-server xkbcommon

all: hypr-caret.so

hypr-caret.so: main.cpp
	$(CXX) -shared -fPIC --no-gnu-unique -std=c++2c $(CXXFLAGS) \
		$(shell pkg-config --cflags $(PKGS)) main.cpp -o $@

clean:
	rm -f hypr-caret.so

.PHONY: all clean
