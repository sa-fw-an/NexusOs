# Security

**Please do not open a public issue for a security problem.** Report it under
[Security → Report a vulnerability](https://github.com/sa-fw-an/NexusOs/security/advisories/new); only the maintainer can read it there.

Say what an attacker needs, what they get, and how to repeat it. Leave out your own passwords, keys and personal files.

## Which version gets fixes

The newest one, on `main`. `./install.sh update` installs it.

## What counts

- Text from outside (window titles, notifications, media titles, file names, network names, the clipboard) that runs as a command or opens something by itself
- A way past the lock screen, or a lock screen that opens after an error
- A program without administrator rights that gets them through a file or rule of NexusOS
- Keys, passwords or private files that other users or programs can read, or that are sent somewhere without a clear yes
- A download that is installed although it was changed

Problems in Hyprland, Quickshell or other packages belong to those projects. If NexusOS makes them worse, report them here too.
