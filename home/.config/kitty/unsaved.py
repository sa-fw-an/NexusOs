# Loaded by nexus.conf (watcher). kitty asks before it closes a window with a running program; for the text editor micro
# this adds which text is not saved yet. micro says it in its title (~/.config/micro/init.lua).
import os

MARK = " (not saved) \u2013 micro"


def unsaved(windows):
    for w in windows:
        title = w.child_title or ""
        if title.endswith(MARK) and any(os.path.basename(a) == "micro" for a in (w.child.foreground_cmdline or [])[:1]):
            yield title[: -len(MARK)]


def on_load(boss, data):
    ask = boss.close_windows_with_confirmation_msg

    def with_names(windows, active_window=None):
        windows = list(windows)
        text, number = ask(windows, active_window)
        try:
            names = list(unsaved(windows))
            if names and number:
                text += "\n\nNot saved yet: " + ", ".join(names) + ". Answer No to go back and save (Ctrl+S)."
        except Exception:  # the question of kitty itself always comes
            pass
        return text, number

    boss.close_windows_with_confirmation_msg = with_names
