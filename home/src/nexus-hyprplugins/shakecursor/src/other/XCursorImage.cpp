#include "XCursorImage.hpp"

#include <X11/Xcursor/Xcursor.h>

std::optional<SXCursorPicture> loadXCursorPicture(const std::string& theme, const std::string& shape, int size) {
    XcursorImage* image = XcursorLibraryLoadImage(shape.c_str(), theme.c_str(), size);
    if (!image)
        return {};

    SXCursorPicture picture{
        .width    = (int)image->width,
        .height   = (int)image->height,
        .hotspotX = (int)image->xhot,
        .hotspotY = (int)image->yhot,
        .pixels   = {image->pixels, image->pixels + (size_t)image->width * image->height},
    };

    XcursorImageDestroy(image);
    return picture;
}
