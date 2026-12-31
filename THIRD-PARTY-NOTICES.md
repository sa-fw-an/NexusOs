# Third-party notices

NexusOS as a whole is under the GNU General Public License, version 3 (`LICENSE`), because its main shell is derived from
[end-4/dots-hyprland](https://github.com/end-4/dots-hyprland) and takes parts from [caelestia-dots/shell](https://github.com/caelestia-dots/shell),
both GPL-3.0. The parts below come from projects under other licences, all compatible with GPL-3.0; their notices are kept here.
`home/.config/nexusos/CREDITS.md` lists what was taken from where.

| Part | Files | Licence |
|---|---|---|
| Hyprbars plugin | `home/src/nexus-hyprplugins/hyprbars*` | BSD 3-Clause, Hypr Development |
| Shake to find the pointer | `home/src/nexus-hyprplugins/shakecursor/` | MIT, Virt; `LICENSE` in that folder |
| Parts of DankMaterialShell / dux-shell, dux-qml-common | named in CREDITS.md | MIT, Avenge Media LLC |
| Parts of Omarchy | named in CREDITS.md | MIT, David Heinemeier Hansson |
| Parts of Noctalia | named in CREDITS.md | MIT, noctalia-dev |
| Break reminders | `home/.config/quickshell/nexus/services/screenTime/breaks.js`, after `js/misc/breakManager.js` of GNOME Shell | GPL-2.0-or-later, GNOME Foundation, Inc. |
| Video Player's menu entry | `home/.local/share/applications/org.gnome.Showtime.desktop`, from Showtime | GPL-3.0-or-later, kramo |
| fuzzysort | `home/.config/quickshell/nexus/modules/common/functions/fuzzysort.js` | MIT, Stephen Kamenar |
| fuzzysort's queue | in the same file, after FastPriorityQueue.js | Apache 2.0, Daniel Lemire |
| Cava shaders | `home/.config/cava/shaders/` | MIT, Karl Stavestrand; `orion_*.frag`: MIT, rezky_nightky |
| Kitty search | `home/.config/kitty/search.py`, `scroll_mark.py` | GPL-3.0, Trygve Aaberge |
| VS Code syntax colours | `home/.config/nexusos/theme/vscode/` | MIT, Microsoft Corporation |
| Material shapes | `home/.config/quickshell/nexus/modules/common/widgets/shapes/` | Apache 2.0, `LICENSE` in that folder |
| Wayland protocol files | `home/src/nexus-rdp/protocols/` | notices in the files |
| Tela circle icons | `home/.local/share/icons/NexusOS*` | GPL-3.0, Vince Liuice; with icons from Papirus (GPL-3.0) |
| Fedora symbol | `home/.config/quickshell/nexus/assets/icons/fedora-symbolic.svg` | Font Awesome Free 6.2.1, CC BY 4.0 |
| Google Sans Flex | `home/.local/share/fonts/illogical-impulse-google-sans-flex/` | SIL Open Font License 1.1, Google LLC |
| Silkscreen | `home/.local/share/fonts/silkscreen/` | SIL Open Font License 1.1, The Silkscreen Project Authors |

Names and logos of companies, distributions and apps in the icon sets are trademarks of their owners. They are used only to
point to those products; NexusOS is not connected with or endorsed by any of them.

## BSD 3-Clause (Hyprbars)

```
Copyright (c) 2023, Hypr Development

Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions are met:

1. Redistributions of source code must retain the above copyright notice, this
   list of conditions and the following disclaimer.

2. Redistributions in binary form must reproduce the above copyright notice,
   this list of conditions and the following disclaimer in the documentation
   and/or other materials provided with the distribution.

3. Neither the name of the copyright holder nor the names of its
   contributors may be used to endorse or promote products derived from
   this software without specific prior written permission.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE
FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR
SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER
CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY,
OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
```

## MIT

```
Copyright (c) 2025-2026 Avenge Media LLC
Copyright 2024 Virt
Copyright (c) David Heinemeier Hansson
Copyright (c) 2025 noctalia-dev
Copyright (c) 2018 Stephen Kamenar
Copyright (c) 2026 rezky_nightky
Copyright (c) 2015 Karl Stavestrand <karl@stavestrand.no>
Copyright (c) 2015 - present Microsoft Corporation

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```
