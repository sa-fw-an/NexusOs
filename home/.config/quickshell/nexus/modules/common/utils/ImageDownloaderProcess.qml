import QtQuick
import Quickshell.Io
import qs.modules.common
import qs.modules.common.functions

Process {
    id: root

    signal done(string path, int width, int height);
    required property string filePath;
    required property string sourceUrl;
    property string downloadUserAgent: Config.options?.networking.userAgent ?? ""
    
    // C02 (ENGINEERING.md: positional args, never interpolate into `bash -c`): the path, URL and user agent are
    // passed as $1..$3 of a fixed script, so a quote in a URL can no longer break out of the command.
    running: true
    command: ["bash", "-c",
        'ua=(); [ -n "$3" ] && ua=(-A "$3"); mkdir -p "$(dirname -- "$1")"; { [ -f "$1" ] || curl -sSL --proto =http,https "${ua[@]}" -o "$1" --url "$2"; } && file -- "$1"',
        "nexus-image-download", FileUtils.trimFileProtocol(root.filePath), root.sourceUrl, root.downloadUserAgent]
    stdout: StdioCollector {
        id: imageSizeOutputCollector
        onStreamFinished: {
            const output = imageSizeOutputCollector.text.trim();
            const match = output.match(/(\d+)\s*x\s*(\d+)/);

            if (match) {
                const width = Number(match[1]);
                const height = Number(match[2]);
                root.done(root.filePath, width, height);
            }
        }
    }
}
