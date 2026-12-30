pragma Singleton
import Quickshell

// Starts what the user asked for and tells them when it does not work: ~/.local/bin/nexus-do does the checking, so it
// also works when the panel closes or the shell reloads meanwhile. `fail` is the message: "Couldn't open report.pdf".
Singleton {
    id: root
    readonly property string tool: `${Quickshell.env("HOME")}/.local/bin/nexus-do`

    // an app, a file or a page (argv, no shell)
    function launch(cmd: var, fail: string): void { Quickshell.execDetached([root.tool, fail, "--"].concat(cmd)); }
    // a short command that ends: its last error line is part of the message
    function run(cmd: var, fail: string): void { Quickshell.execDetached([root.tool, "--wait", fail, "--"].concat(cmd)); }
    // the same without the 30 s limit: going to sleep may last the whole night
    function runLong(cmd: var, fail: string): void { Quickshell.execDetached([root.tool, "--wait-long", fail, "--"].concat(cmd)); }
    // a command line from config.json (apps.*)
    function shell(line: string, fail: string): void { Quickshell.execDetached([root.tool, "--shell", fail, line]); }
    // a link that came with a text from somewhere else: web pages and mail addresses only, a link can name a file or a program too
    function web(url: string): void { if (/^(https?|mailto):/i.test(url)) Qt.openUrlExternally(url); }
    function say(title: string, text: string): void { Quickshell.execDetached([root.tool, "--say", title, text]); }
}
