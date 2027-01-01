"""What opens what. One table for the list of default apps (`main.py defaults`), for the window that says what is missing
(main.py) and for Settings > Apps. Desktop ids are in the order of preference; the first installed one is the default."""

# ---- the order and the words of the "get programs" lists: key, group, one plain sentence
CATALOGUE = [
    ("firefox", "web", "Browse the web"), ("chromium", "web", "Browse the web with the base of Google Chrome"),
    ("mail", "mail", "Mail, calendar and contacts on this computer"), ("office", "office", "Word, Excel and PowerPoint files"), ("books", "office", "Read e-books"),
    ("calendar", "calendar", "A calendar that keeps your events"), ("music", "music", "Your music collection"), ("photos", "photos", "Sort and improve your photos"), ("gimp", "photos", "Edit pictures, also Photoshop files"),
    ("telegram", "chat", "Telegram on this computer"), ("camera", "camera", "Take pictures and films with the camera"), ("disks", "files", "Format USB sticks and see disks"),
    ("phones", "files", "Photos from an iPhone or camera by cable"), ("shares", "files", "Shared folders of Windows computers"), ("torrents", "files", "Load torrents"), ("archives", "files", "Old archives (cab, arj, ace) and 7z archives with a password"),
    ("scan", "other", "Scan paper with a scanner or printer"),
    ("calculator", "other", "Calculator"), ("maps", "other", "Maps and recorded tracks"), ("passwords", "other", "Keep passwords in one locked file"), ("remote", "other", "See the screen of another computer"),
    ("editor", "other", "A simple editor for text files"),
]

# snap: what the store said in December 2026 (MB), for the packages of Ubuntu that only fetch a snap
# ---- programs offered: packages for Arch (official repositories) and Ubuntu (archive), memory with one small file open
OFFERS = {
    "office": dict(name="LibreOffice", arch=["libreoffice-fresh"], ubuntu=["libreoffice-writer", "libreoffice-calc", "libreoffice-impress", "libreoffice-draw", "libreoffice-gtk3"], memory=240,
                   ids=["libreoffice-writer.desktop", "libreoffice-startcenter.desktop"]),
    "firefox": dict(name="Firefox", snap=313, arch=["firefox"], ubuntu=["firefox"], memory=0, ids=["firefox.desktop", "org.mozilla.firefox.desktop", "firefox_firefox.desktop"]),
    "chromium": dict(name="Chromium", snap=200, arch=["chromium"], ubuntu=["chromium-browser"], memory=0, ids=["chromium.desktop", "chromium_chromium.desktop", "chromium-browser.desktop"]),
    "calendar": dict(name="GNOME Calendar", arch=["gnome-calendar"], ubuntu=["gnome-calendar"], memory=0, ids=["org.gnome.Calendar.desktop"]),
    "music": dict(name="Rhythmbox", arch=["rhythmbox"], ubuntu=["rhythmbox"], memory=0, ids=["org.gnome.Rhythmbox3.desktop", "rhythmbox.desktop"]),
    "photos": dict(name="Shotwell", arch=["shotwell"], ubuntu=["shotwell"], memory=0, ids=["org.gnome.Shotwell.desktop"]),
    "telegram": dict(name="Telegram", arch=["telegram-desktop"], ubuntu=["telegram-desktop"], memory=0, ids=["org.telegram.desktop.desktop", "telegram-desktop_telegram-desktop.desktop"]),
    "mail": dict(name="Thunderbird", snap=241, arch=["thunderbird"], ubuntu=["thunderbird"], memory=0, ids=["org.mozilla.Thunderbird.desktop", "thunderbird.desktop", "thunderbird_thunderbird.desktop"]),
    "books": dict(name="Foliate", arch=["foliate"], ubuntu=["foliate"], memory=0, ids=["com.github.johnfactotum.Foliate.desktop"]),
    "fuse": dict(name="FUSE 2", arch=["fuse2"], ubuntu=["libfuse2t64"], memory=0, ids=[], test="fuse2"),
    "fonts": dict(name="Fonts", arch=["gnome-font-viewer"], ubuntu=["gnome-font-viewer"], memory=0, ids=["org.gnome.font-viewer.desktop"]),
    "torrents": dict(name="Transmission", arch=["transmission-gtk"], ubuntu=["transmission-gtk"], memory=0, ids=["transmission-gtk.desktop"]),
    "gimp": dict(name="GIMP", arch=["gimp"], ubuntu=["gimp"], memory=0, ids=["gimp.desktop", "org.gimp.GIMP.desktop"]),
    "krita": dict(name="Krita", arch=["krita"], ubuntu=["krita"], memory=0, ids=["org.kde.krita.desktop"]),
    "raw": dict(name="RawTherapee", arch=["rawtherapee"], ubuntu=["rawtherapee"], memory=0, ids=["rawtherapee.desktop"]),
    "cad": dict(name="LibreCAD", arch=["librecad"], ubuntu=["librecad"], memory=0, ids=["librecad.desktop"]),
    "blender": dict(name="Blender", arch=["blender"], ubuntu=["blender"], memory=0, ids=["blender.desktop"]),
    "xps": dict(name="MuPDF", arch=["mupdf"], ubuntu=["mupdf"], memory=0, ids=["mupdf.desktop"]),
    "help": dict(name="xCHM", arch=["xchm"], ubuntu=["xchm"], memory=0, ids=["xchm.desktop"]),
    "passwords": dict(name="KeePassXC", arch=["keepassxc"], ubuntu=["keepassxc"], memory=0, ids=["org.keepassxc.KeePassXC.desktop"]),
    "remote": dict(name="Remmina", arch=["remmina", "freerdp"], ubuntu=["remmina", "remmina-plugin-rdp"], memory=0, ids=["org.remmina.Remmina-file.desktop", "org.remmina.Remmina.desktop"]),
    "database": dict(name="DB Browser for SQLite", arch=["sqlitebrowser"], ubuntu=["sqlitebrowser"], memory=0, ids=["sqlitebrowser.desktop"]),
    "maps": dict(name="Maps", arch=["gnome-maps"], ubuntu=["gnome-maps"], memory=0, ids=["org.gnome.Maps.desktop"]),
    "archives": dict(name="File Roller", arch=["file-roller", "unarchiver", "7zip"], ubuntu=["file-roller", "unar", "7zip"], memory=0, ids=["org.gnome.FileRoller.desktop"]),
    "scan": dict(name="Document Scanner", arch=["simple-scan", "sane-airscan"], ubuntu=["simple-scan", "sane-airscan"], memory=0, ids=["simple-scan.desktop", "org.gnome.SimpleScan.desktop"]),
    "disks": dict(name="Disks", arch=["gnome-disk-utility", "exfatprogs", "ntfs-3g"], ubuntu=["gnome-disk-utility", "exfatprogs", "ntfs-3g"], memory=0, ids=["org.gnome.DiskUtility.desktop"]),
    "camera": dict(name="Camera", arch=["snapshot"], ubuntu=["gnome-snapshot"], memory=0, ids=["org.gnome.Snapshot.desktop"]),
    "calculator": dict(name="Calculator", arch=["gnome-calculator"], ubuntu=["gnome-calculator"], memory=0, ids=["org.gnome.Calculator.desktop"]),
    "phones": dict(name="Photos from iPhones and cameras", arch=["gvfs-gphoto2", "gvfs-afc"], ubuntu=["gvfs-backends"], memory=0, ids=[], test="/usr/share/gvfs/mounts/gphoto2.mount"),
    "editor": dict(name="Text Editor", arch=["gnome-text-editor"], ubuntu=["gnome-text-editor"], memory=0, ids=["org.gnome.TextEditor.desktop"]),
    "shares": dict(name="Windows shares", arch=["gvfs-smb"], ubuntu=["gvfs-backends"], memory=0, ids=[], test="/usr/share/gvfs/mounts/smb.mount"),
}

LO = "libreoffice-"
WPS = "wps-office-"
OO = "onlyoffice-desktopeditors.desktop"
OX = "application/vnd.openxmlformats-officedocument."
OD = "application/vnd.oasis.opendocument."
FILES, LOUPE, PAPERS, MPV = "org.gnome.Nautilus.desktop", "org.gnome.Loupe.desktop", "org.gnome.Papers.desktop", "mpv.desktop"
ME = "org.nexus.Open.desktop"
# a browser asks "Open NAME?" with the name of the entry, so links that have a name of their own get an entry of their own; all start nexus-open
MINE = {"Mail": ("mailto",), "Calendar": ("webcal", "webcals"), "Phone": ("tel", "sms", "callto", "sip", "facetime"), "Maps": ("geo", "maps"),
        "Folder": ("smb", "ftp", "ftps", "sftp", "dav", "davs", "nfs", "mtp")}


def me(mime):
    scheme = mime.removeprefix("x-scheme-handler/")
    return next((f"org.nexus.Open.{k}.desktop" for k, v in MINE.items() if mime != scheme and scheme in v), ME)


def is_me(desktop):
    return bool(desktop) and desktop.startswith("org.nexus.Open.")


def types_all():
    """The MimeType line of org.nexus.Open.Any.desktop. A default alone is enough for Files and xdg-open, but the "Open with" window that sandboxed programs get (the portal) lists only entries that name the type: it came up empty.
    That entry lies in ~/.local/share/nexusos/session, which only the Hyprland session searches (hypr/hyprland/env.lua), after all others: in ~/.local/share/applications it would come first and take files over in GNOME or KDE."""
    return "".join(t + ";" for t in dict.fromkeys(t for v in KINDS.values() if v.get("do", "offer") for t in v["types"]))


# ---- kinds of files: do = what happens when none of `apps` is there
# offer (install one program) | text | browser | event | contacts | letter | link | pdf (converted) | program | say
KINDS = {
    "folder": dict(apps=[FILES], types=["inode/directory"], do=None),
    "word": dict(what="Word documents", offer="office", apps=[LO + "writer.desktop", OO, WPS + "wps.desktop", "abiword.desktop"], types=[
        "application/msword", "application/msword-template", "application/rtf", "text/rtf", OX + "wordprocessingml.document", OX + "wordprocessingml.template",
        "application/vnd.ms-word.document.macroEnabled.12", "application/vnd.ms-word.template.macroEnabled.12", "application/vnd.ms-word.document.macroenabled.12",
        OD + "text", OD + "text-template", OD + "text-flat-xml", OD + "text-master", "application/vnd.wordperfect", "application/vnd.ms-works", "application/vnd.apple.pages", "application/x-iwork-pages-sffpages"]),
    "sheet": dict(what="Excel tables", offer="office", apps=[LO + "calc.desktop", OO, WPS + "et.desktop", "org.gnumeric.gnumeric.desktop"], types=[
        "application/vnd.ms-excel", "application/msexcel", OX + "spreadsheetml.sheet", OX + "spreadsheetml.template", "application/vnd.ms-excel.sheet.macroEnabled.12",
        "application/vnd.ms-excel.sheet.macroenabled.12", "application/vnd.ms-excel.sheet.binary.macroEnabled.12", "application/vnd.ms-excel.sheet.binary.macroenabled.12",
        "application/vnd.ms-excel.template.macroEnabled.12", OD + "spreadsheet", OD + "spreadsheet-template", OD + "spreadsheet-flat-xml", "application/vnd.apple.numbers", "application/x-iwork-numbers-sffnumbers", "application/x-dbf"]),
    "table": dict(what="Tables", offer="office", text=True, apps=[LO + "calc.desktop", OO, WPS + "et.desktop", "org.gnumeric.gnumeric.desktop"], types=["text/csv", "text/tab-separated-values", "application/csv"]),
    "slides": dict(what="PowerPoint presentations", offer="office", apps=[LO + "impress.desktop", OO, WPS + "wpp.desktop"], types=[
        "application/vnd.ms-powerpoint", OX + "presentationml.presentation", OX + "presentationml.slideshow", OX + "presentationml.template",
        "application/vnd.ms-powerpoint.presentation.macroEnabled.12", "application/vnd.ms-powerpoint.presentation.macroenabled.12", "application/vnd.ms-powerpoint.slideshow.macroEnabled.12",
        OD + "presentation", OD + "presentation-template", OD + "presentation-flat-xml", "application/vnd.apple.keynote", "application/x-iwork-keynote-sffkey"]),
    "drawing": dict(what="Office drawings", offer="office", apps=[LO + "draw.desktop"], types=[
        OD + "graphics", OD + "graphics-template", "application/vnd.visio", "application/vnd.ms-visio.drawing.main+xml", "application/vnd.ms-visio.drawing", "application/vnd.ms-publisher", "application/x-mspublisher"]),
    "book": dict(what="E-books", offer="books", apps=["com.github.johnfactotum.Foliate.desktop", "org.kde.okular.desktop", "calibre-ebook-viewer.desktop", "calibre-gui.desktop", "mupdf.desktop"], types=[
        "application/epub+zip", "application/x-mobipocket-ebook", "application/vnd.amazon.mobi8-ebook", "application/x-mobi8-ebook", "application/vnd.amazon.ebook", "application/x-fictionbook+xml", "application/x-zip-compressed-fb2"]),
    "pdf": dict(apps=[PAPERS, "org.gnome.Evince.desktop", "org.kde.okular.desktop"], do="browser", types=[
        "application/pdf", "application/x-bzpdf", "application/x-gzpdf", "application/x-xzpdf", "application/x-ext-pdf", "application/illustrator", "image/vnd.djvu", "image/vnd.djvu+multipage", "application/x-ext-djvu", "application/x-ext-djv",
        "application/vnd.comicbook-rar", "application/vnd.comicbook+zip", "application/x-cbr", "application/x-cbz", "application/x-cb7", "application/x-cbt", "application/x-ext-cbr", "application/x-ext-cbz", "application/x-ext-cb7", "application/x-ext-cbt"]),
    "postscript": dict(apps=["org.gnome.Evince.desktop", "org.kde.okular.desktop"], do="pdf", types=["application/postscript", "image/x-eps", "application/x-gzpostscript"]),
    "xps": dict(what="XPS documents", offer="xps", apps=["org.kde.okular.desktop", "mupdf.desktop", "mupdf-gl.desktop"], types=["application/vnd.ms-xpsdocument", "application/oxps"]),
    "help": dict(what="Windows help files", offer="help", apps=["org.kde.okular.desktop", "org.kde.kchmviewer.desktop", "xchm.desktop"], types=["application/vnd.ms-htmlhelp", "application/x-chm"]),
    "picture": dict(apps=[LOUPE, "org.gnome.eog.desktop", "org.kde.gwenview.desktop"], do="browser", types=[
        "image/jpeg", "image/png", "image/apng", "image/gif", "image/webp", "image/bmp", "image/tiff", "image/svg+xml", "image/svg+xml-compressed", "image/heif", "image/heic", "image/avif", "image/jxl", "image/jp2", "image/x-jp2-codestream",
        "image/vnd.microsoft.icon", "image/x-icon", "image/x-win-bitmap", "image/x-tga", "image/x-dds", "image/x-exr", "image/qoi", "image/x-qoi", "image/x-portable-anymap", "image/x-portable-bitmap", "image/x-portable-graymap",
        "image/x-portable-pixmap", "image/x-xbitmap", "image/x-xpixmap"]),
    # not Loupe: real files of eight cameras (December 2026): it cannot open Sony, Canon, Olympus, Fuji and Panasonic, and shows Nikon and DNG only as a tiny picture
    "raw": dict(what="Camera raw pictures", offer="raw", preview=True, apps=["rawtherapee.desktop", "org.darktable.darktable.desktop", "darktable.desktop"], types=[
        "image/x-canon-cr2", "image/x-canon-crw", "image/x-nikon-nef", "image/x-nikon-nrw", "image/x-sony-arw", "image/x-sony-sr2", "image/x-adobe-dng", "image/x-dcraw", "image/x-epson-erf", "image/x-pentax-pef", "image/x-minolta-mrw",
        "image/x-canon-cr3", "image/x-fuji-raf", "image/x-olympus-orf", "image/x-panasonic-rw2", "image/x-panasonic-raw", "image/x-kodak-kdc", "image/x-kodak-dcr", "image/x-sigma-x3f"]),
    "layers": dict(what="Photoshop and GIMP pictures", offer="gimp", apps=["gimp.desktop", "org.gimp.GIMP.desktop", "org.kde.krita.desktop"], types=["image/vnd.adobe.photoshop", "image/x-psd", "image/x-xcf", "image/x-compressed-xcf", "application/dicom"]),
    "krita": dict(what="Krita pictures", offer="krita", apps=["org.kde.krita.desktop"], types=["application/x-krita", "image/openraster"]),
    "cad": dict(what="DXF drawings", offer="cad", apps=["librecad.desktop", "org.freecad.FreeCAD.desktop"], types=["image/vnd.dxf", "image/x-dxf"]),
    "blender": dict(what="Blender scenes", offer="blender", apps=["blender.desktop"], types=["application/x-blender"]),
    "font": dict(what="Fonts", offer="fonts", apps=["org.gnome.font-viewer.desktop", "org.kde.kfontview.desktop"], types=["font/ttf", "font/otf", "font/woff", "font/woff2", "font/collection", "font/sfnt", "application/x-font-ttf", "application/x-font-otf", "application/font-woff", "application/vnd.ms-opentype", "application/vnd.oasis.opendocument.formula-template"]),
    "video": dict(what="Films", do="browser", apps=["org.gnome.Showtime.desktop", MPV, "vlc.desktop", "io.github.celluloid_player.Celluloid.desktop"], types=[
        "video/mp4", "video/x-matroska", "video/matroska", "video/webm", "video/quicktime", "video/x-msvideo", "video/vnd.avi", "video/avi", "video/x-ms-wmv", "video/x-ms-asf", "application/vnd.ms-asf", "video/x-flv", "video/mpeg", "video/3gpp", "video/3gpp2", "video/mp2t", "video/ogg",
        "video/x-theora+ogg", "video/x-ogm+ogg", "video/x-m4v", "application/vnd.rn-realmedia", "video/dv", "application/mxf"]),
    "music": dict(what="Music", do="browser", apps=[MPV, "vlc.desktop", "org.gnome.Decibels.desktop"], types=[
        "audio/mpeg", "audio/mp4", "audio/x-m4a", "audio/x-m4b", "audio/x-m4r", "audio/aac", "audio/x-hx-aac-adts", "audio/flac", "audio/x-wav", "audio/wav", "audio/vnd.wave", "audio/ogg", "audio/x-vorbis+ogg", "audio/x-opus+ogg", "audio/x-ms-wma", "audio/x-aiff", "audio/aiff", "audio/AMR", "audio/amr",
        "audio/x-ape", "audio/x-matroska", "audio/matroska", "audio/webm", "application/ogg", "audio/x-mpegurl", "audio/mpegurl", "application/vnd.apple.mpegurl", "audio/x-scpls", "application/x-cue"]),
    "midi": dict(do="say", title="NexusOS cannot play MIDI files", say="“%1” holds only the notes, and playing them needs a set of instruments. Look for the same piece as MP3.", types=["audio/midi", "audio/x-midi"]),
    "archive": dict(apps=[FILES, "org.gnome.FileRoller.desktop", "org.kde.ark.desktop"], do=None, types=[
        "application/zip", "application/x-zip-compressed", "application/vnd.rar", "application/x-rar", "application/x-7z-compressed", "application/x-tar", "application/x-compressed-tar", "application/x-bzip-compressed-tar", "application/x-bzip2-compressed-tar",
        "application/x-xz-compressed-tar", "application/x-zstd-compressed-tar", "application/x-lzma-compressed-tar", "application/gzip", "application/x-gzip", "application/x-bzip2", "application/x-bzip", "application/bzip2", "application/x-xz", "application/zstd", "application/x-lzma",
        "application/x-cpio", "application/x-lha", "application/x-lzh-compressed", "application/x-java-archive", "application/java-archive"]),
    "oldarchive": dict(what="Old archives", offer="archives", apps=["org.gnome.FileRoller.desktop", "org.kde.ark.desktop"], types=["application/vnd.ms-cab-compressed", "application/x-arj", "application/x-ace", "application/x-stuffit", "application/x-alz"]),
    "image": dict(apps=["org.gnome.DiskUtility.desktop"], first=["nexus-disk-image-mounter.desktop"], do=None, types=["application/x-iso9660-image", "application/vnd.efi.iso", "application/x-cd-image", "application/x-raw-disk-image", "application/vnd.efi.img"]),
    "machine": dict(apps=["org.gnome.Boxes.desktop", "virt-manager.desktop", "virtualbox.desktop"], do="say", title="This is the disk of a virtual computer", say="“%1” only starts inside a program for virtual computers, such as GNOME Boxes or VirtualBox.",
                    types=["application/x-vmdk-disk", "application/x-qemu-disk", "application/x-vhd-disk", "application/x-vhdx-disk", "application/x-virtualbox-vdi", "application/x-virtualbox-vhd", "application/x-virtualbox-ova", "application/ovf"]),
    "page": dict(apps=["firefox.desktop", "org.mozilla.firefox.desktop", "firefox_firefox.desktop", "brave-browser.desktop", "google-chrome.desktop", "chromium.desktop", "chromium_chromium.desktop", "org.gnome.Epiphany.desktop"], do="browser",
                 types=["x-scheme-handler/https", "x-scheme-handler/http", "text/html", "application/xhtml+xml"]),
    "web": dict(apps=[], do="browser", types=["application/x-mimearchive", "multipart/related"]),
    "event": dict(apps=["org.gnome.Calendar.desktop", "org.mozilla.Thunderbird.desktop", "thunderbird.desktop", "org.kde.korganizer.desktop"], do="event", types=["text/calendar", "application/ics", "text/x-vcalendar"]),
    "contacts": dict(apps=["org.gnome.Contacts.desktop", "org.kde.kaddressbook.desktop"], do="contacts", types=["text/vcard", "text/x-vcard", "text/directory"]),
    "letter": dict(apps=["org.mozilla.Thunderbird.desktop", "thunderbird.desktop", "org.gnome.Evolution.desktop", "org.gnome.Geary.desktop"], do="letter", types=["message/rfc822", "application/mbox"]),
    "outlook": dict(do="say", title="Only Outlook opens this file", say="No free program opens “%1” well. Ask for the mail as an .eml file, or open it in Outlook on the web.", types=["application/vnd.ms-outlook", "application/vnd.ms-outlook-pst"]),
    "onenote": dict(do="say", title="Only OneNote opens this file", say="No free program opens “%1”. Ask for the notes as a PDF, or open them in OneNote on the web.", types=["application/onenote", "application/msonenote"]),
    "access": dict(do="say", title="Only Microsoft Access opens this file", say="No free program opens “%1” well. Ask for the tables as Excel or CSV files.", types=["application/vnd.ms-access", "application/x-msaccess", "application/msaccess"]),
    "indesign": dict(do="say", title="Only Adobe InDesign opens this file", say="Ask for “%1” as a PDF.", types=["application/x-indesign", "application/x-adobe-indesign"]),
    "dwg": dict(do="say", title="Only CAD programs open this file", say="No free program opens “%1” well. Ask for it as DXF or PDF.", types=["image/vnd.dwg", "application/acad", "image/x-dwg"]),
    "model": dict(apps=["f3d.desktop", "org.gnome.Exhibit.desktop", "PrusaSlicer.desktop", "org.freecad.FreeCAD.desktop", "blender.desktop"], do="say", title="No program for 3D models", say="There is no light program for “%1”. FreeCAD and PrusaSlicer open such files.",
                  types=["model/stl", "application/sla", "model/x.stl-ascii", "model/x.stl-binary", "model/3mf", "application/vnd.ms-package.3dmanufacturing-3dmodel+xml", "model/obj", "model/step", "application/step"]),
    "flash": dict(do="say", title="Flash is no longer supported", say="“%1” is a Flash film. No current program plays it safely.", types=["application/vnd.adobe.flash.movie", "application/x-shockwave-flash"]),
    "windows": dict(apps=["wine.desktop"], do="say", title="This is a program for Windows", say="“%1” does not run here. Look for a version for Linux, or for a web page that does the same.", search=True,
                    types=["application/x-msdownload", "application/vnd.microsoft.portable-executable", "application/x-ms-dos-executable", "application/x-dosexec", "application/x-msdos-program", "application/x-msi", "application/msix", "application/appx", "application/x-ole-storage"]),
    "mac": dict(do="say", title="This is a program for the Mac", say="“%1” does not run here. Look for a version for Linux, or for a web page that does the same.", search=True, types=["application/x-apple-diskimage", "application/x-xar", "application/vnd.apple.installer+xml"]),
    "android": dict(apps=["waydroid.desktop"], do="say", title="This is an app for Android phones", say="“%1” does not run here. Install it on a phone, or look for a version for Linux.", search=True, types=["application/vnd.android.package-archive"]),
    "deb": dict(apps=["org.gnome.Software.desktop", "snap-store_snap-store.desktop"], do="package", title="This program is packed for Debian and Ubuntu", say="“%1” does not install on this computer. Look for the same program in the software search.", search=True, types=["application/vnd.debian.binary-package", "application/x-deb"]),
    "rpm": dict(do="say", title="This program is packed for Fedora", say="“%1” does not install on this computer. Look for a version for this system.", search=True, types=["application/x-rpm", "application/x-source-rpm", "application/x-redhat-package-manager"]),
    "flatpak": dict(apps=["org.gnome.Software.desktop", "org.kde.discover.desktop"], do="say", title="This program needs Flatpak", say="“%1” installs through Flatpak, which NexusOS does not use. Look for the same program for this system.", search=True, types=["application/vnd.flatpak.ref", "application/vnd.flatpak.repo", "application/vnd.flatpak"]),
    "snap": dict(apps=["snap-store_snap-store.desktop"], do="say", title="This program is packed as a snap", say="“%1” does not install by a double click. Look for the same program for this system.", search=True, types=["application/vnd.snap"]),
    "appimage": dict(apps=[], do="program", types=["application/vnd.appimage", "application/x-iso9660-appimage"]),
    "shortcut": dict(apps=[], do="link", types=["application/x-mswinurl", "application/x-ms-shortcut", "application/x-webloc"]),
    "torrent": dict(what="Torrents", offer="torrents", apps=["transmission-gtk.desktop", "org.qbittorrent.qBittorrent.desktop", "de.haeckerfelix.Fragments.desktop", "org.kde.ktorrent.desktop"], types=["application/x-bittorrent", "x-scheme-handler/magnet"]),
    "passwords": dict(what="KeePass password files", offer="passwords", apps=["org.keepassxc.KeePassXC.desktop"], types=["application/x-keepass2", "application/x-keepassxc", "application/x-keepass"]),
    "remote": dict(what="Remote desktop files", offer="remote", apps=["org.remmina.Remmina-file.desktop", "org.remmina.Remmina.desktop"], types=["application/x-rdp", "x-scheme-handler/rdp", "x-scheme-handler/vnc"]),
    "database": dict(what="SQLite databases", offer="database", apps=["sqlitebrowser.desktop"], types=["application/vnd.sqlite3", "application/x-sqlite3", "application/x-sqlite2"]),
    "map": dict(what="Maps and tracks", offer="maps", apps=["org.gnome.Maps.desktop"], types=["application/gpx+xml", "application/geo+json", "application/vnd.google-earth.kml+xml"]),
    "secret": dict(apps=["org.gnome.seahorse.Application.desktop", "org.kde.kleopatra.desktop"], do="say", title="This file is encrypted", say="“%1” opens only with the key it was locked for.", types=["application/pgp-encrypted"]),
    "signature": dict(apps=["org.kde.kleopatra.desktop"], do="say", title="This is a signature, not a document", say="“%1” belongs to a second file and proves who made it. You can ignore it.", types=["application/pgp-signature", "application/pkcs7-signature"]),
    "vpn": dict(do="vpn", title="This file sets up a VPN", say="Open Settings, Network and choose “%1” there.", types=["application/x-openvpn-profile"]),
    "download": dict(do="say", title="This download is not finished", say="“%1” becomes a normal file when the browser has all of it. If the browser is closed, start the download again.", types=["application/x-partial-download"]),
    "text": dict(apps=["org.gnome.TextEditor.desktop", "org.kde.kate.desktop"], do="text", types=[
        "text/plain", "text/markdown", "text/x-markdown", "text/x-log", "application/json", "application/x-yaml", "application/yaml", "application/xml", "text/xml", "text/css", "text/javascript", "application/javascript", "application/x-javascript",
        "application/x-shellscript", "application/x-sh", "text/x-shellscript", "text/x-python", "text/x-python3", "text/x-csrc", "text/x-chdr", "text/x-c", "text/x-c++src", "text/x-c++hdr", "text/x-c++", "text/x-java", "text/x-rust", "text/rust", "text/x-go", "text/x-lua", "text/x-cmake",
        "text/x-makefile", "text/x-sql", "text/x-tex", "text/x-php", "application/x-typescript",
        "application/x-zerosize", "application/sql", "application/x-php", "application/x-bat", "application/x-powershell", "text/x-ms-regedit", "application/toml", "text/x-bibtex", "text/x-nfo", "text/x-readme", "application/x-subrip", "text/vtt", "text/x-ssa", "text/x-msdos-batch",
        "text/x-opml+xml", "application/x-desktop", "application/x-ipynb+json", "text/x-ini", "application/x-java-jnlp-file", "text/troff", "text/x-diff", "text/x-patch", "application/x-perl", "application/x-ruby", "text/x-csharp", "text/x-kotlin", "text/x-sass", "text/x-scss",
        "text/x-uri", "text/x-vhdl", "application/pgp-keys", "text/html+php", "text/x-script.python", "text/x-objective-c", "text/x-swift", "text/x-typescript", "text/vnd.trolltech.linguist"]),
    "unknown": dict(apps=[], do="unknown", types=["application/octet-stream", "application/x-ole-storage", "application/x-executable", "application/x-pie-executable", "application/x-coff", "application/x-object", "application/x-sharedlib"]),
    # ---- links
    "mail": dict(apps=["org.mozilla.Thunderbird.desktop", "thunderbird.desktop", "thunderbird_thunderbird.desktop", "org.gnome.Evolution.desktop", "org.gnome.Geary.desktop"], do="mail", types=["x-scheme-handler/mailto"], ask=True),
    "remotefolder": dict(what="Shared folders", apps=[FILES], do="folder", types=["x-scheme-handler/ftp", "x-scheme-handler/ftps", "x-scheme-handler/sftp", "x-scheme-handler/dav", "x-scheme-handler/davs", "x-scheme-handler/nfs", "x-scheme-handler/mtp"]),
    "share": dict(apps=[], do="folder", types=["x-scheme-handler/smb"]),  # Files needs gvfs-smb for these and only says "not supported" without it
    "place": dict(apps=["org.gnome.Maps.desktop", "openstreetmap-geo-handler.desktop"], do="address", types=["x-scheme-handler/geo"]),
    "address": dict(apps=[], do="address", types=["x-scheme-handler/" + s for s in ("tel", "sms", "callto", "sip", "facetime", "webcal", "webcals", "zoommtg", "zoomus", "msteams", "tg", "whatsapp", "spotify", "steam", "slack", "skype", "xmpp", "irc", "ircs", "news", "feed", "maps", "discord", "obsidian", "notion")],
                    own={"zoommtg": ["Zoom.desktop"], "zoomus": ["Zoom.desktop"], "msteams": ["teams-for-linux.desktop"], "tg": ["org.telegram.desktop.desktop"], "spotify": ["spotify.desktop", "spotify-launcher.desktop"], "steam": ["steam.desktop"],
                         "slack": ["slack.desktop"], "discord": ["discord.desktop"], "obsidian": ["obsidian.desktop"], "irc": ["io.github.Hexchat.desktop"]}),
}

# names that shared-mime-info does not know, so that they arrive as "unknown data"
BY_NAME = {"webloc": "application/x-webloc", "rdp": "application/x-rdp", "one": "application/onenote", "onepkg": "application/onenote", "pst": "application/vnd.ms-outlook-pst", "ost": "application/vnd.ms-outlook-pst", "msg": "application/vnd.ms-outlook",
           "accdb": "application/vnd.ms-access", "mdb": "application/vnd.ms-access", "indd": "application/x-indesign", "dwg": "image/vnd.dwg", "step": "model/step", "stp": "model/step", "stl": "model/stl", "msix": "application/msix", "appx": "application/msix", "msixbundle": "application/msix",
           "pkg": "application/x-xar", "dmg": "application/x-apple-diskimage", "crdownload": "application/x-partial-download", "part": "application/x-partial-download", "db": "application/vnd.sqlite3", "mhtml": "application/x-mimearchive", "mht": "application/x-mimearchive",
           "xlsb": "application/vnd.ms-excel.sheet.binary.macroEnabled.12", "vhd": "application/x-vhd-disk", "obj": "model/obj", "kdbx": "application/x-keepass2", "ics": "text/calendar", "vcs": "text/calendar"}

# mail in the browser: the pages these services register for mail links
SERVICES = {
    "gmail": dict(name="Gmail", url="https://mail.google.com/mail/?view=cm&fs=1&tf=1&to={to}&cc={cc}&bcc={bcc}&su={subject}&body={body}"),
    "outlook": dict(name="Outlook.com", url="https://outlook.live.com/mail/0/deeplink/compose?to={to}&cc={cc}&bcc={bcc}&subject={subject}&body={body}"),
    "office365": dict(name="Outlook for work or school", url="https://outlook.office.com/mail/deeplink/compose?to={to}&cc={cc}&bcc={bcc}&subject={subject}&body={body}"),
    "yahoo": dict(name="Yahoo Mail", url="https://compose.mail.yahoo.com/?to={to}&cc={cc}&bcc={bcc}&subject={subject}&body={body}"),
    "proton": dict(name="Proton Mail", url="https://mail.proton.me/inbox/#mailto={mailto}"),
}


def kind_of(mime):
    for k, v in KINDS.items():
        if mime in v["types"]:
            return k
    return "unknown"


def defaults():
    """The text of hyprland-mimeapps.list: [Default Applications], the first installed program of each line wins."""
    out = ["# Made by nexus-open (scripts/open/table.py). Your own choices are in ~/.config/mimeapps.list and come first.", "[Default Applications]"]
    seen = set()
    for v in KINDS.values():
        for t in v["types"]:
            if t in seen:
                continue
            seen.add(t)
            ids = v.get("first", []) + (v.get("own", {}).get(t.split("/", 1)[1], []) if "own" in v else []) + v.get("apps", [])
            if v.get("do", "offer"):
                ids = ids + [me(t)]
            out.append(f"{t}={';'.join(ids)}")
    return "\n".join(out) + "\n"
