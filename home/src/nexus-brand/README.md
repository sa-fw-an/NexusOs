# nexus-brand

The NexusOS pixel wordmark. `nexus_wordmark.py` is the master; `brand.py` writes it as SVG, PNG and terminal text into `out/` (needs python-pillow).
`splash/` holds the boot splash made from it: `render.py` draws the frames from the current wallpaper and colours, `nexus.script` plays them in Plymouth.
