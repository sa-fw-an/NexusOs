#!/usr/bin/env python3
"""NexusOS file chooser for non-image files (images: ~/.local/bin/nexus-pick-image). A themed GTK3 dialog,
never Qt's/KDE's. Shares the window class "nexus-pick-image" so the same window rules apply.
Prints the chosen path; exit 1 when cancelled.

  pick-file.py [--title T] [--filter "Name:*.ext;*.ext2"]... [--folder DIR] [--directory]
"""
import argparse, os, sys
import gi
gi.require_version("Gtk", "3.0")
from gi.repository import GLib, Gtk

ap = argparse.ArgumentParser()
ap.add_argument("--title", default="Choose a file")
ap.add_argument("--filter", action="append", default=[])
ap.add_argument("--folder", default=os.path.expanduser("~"))
ap.add_argument("--directory", action="store_true")
a = ap.parse_args()

GLib.set_prgname("nexus-pick-image")
action = Gtk.FileChooserAction.SELECT_FOLDER if a.directory else Gtk.FileChooserAction.OPEN
d = Gtk.FileChooserDialog(title=a.title, action=action)
d.add_buttons("Cancel", Gtk.ResponseType.CANCEL, "Open", Gtk.ResponseType.ACCEPT)
d.set_default_response(Gtk.ResponseType.ACCEPT)
d.set_default_size(1000, 640)
if os.path.isdir(os.path.expanduser(a.folder)):
    d.set_current_folder(os.path.expanduser(a.folder))
for spec in a.filter:
    name, _, globs = spec.partition(":")
    f = Gtk.FileFilter()
    f.set_name(name)
    for g in (globs or name).split(";"):
        if g:
            f.add_pattern(g)
    d.add_filter(f)
r = d.run()
path = d.get_filename() if r == Gtk.ResponseType.ACCEPT else None
d.destroy()
if not path:
    sys.exit(1)
print(path)
