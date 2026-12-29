#pragma once

#include <cstdint>
#include <optional>
#include <string>
#include <vector>

/* one image of an xcursor theme; the X11 headers stay out of the other files because their names collide with hyprland's */
struct SXCursorPicture {
    int                   width = 0, height = 0;
    int                   hotspotX = 0, hotspotY = 0;
    std::vector<uint32_t> pixels;
};

/* reads the first frame of a shape, in the size of the theme that is closest to the given one */
std::optional<SXCursorPicture> loadXCursorPicture(const std::string& theme, const std::string& shape, int size);
