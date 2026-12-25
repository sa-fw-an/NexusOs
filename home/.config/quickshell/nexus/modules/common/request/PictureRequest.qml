import QtQuick
import Quickshell
import qs.modules.common
import qs.modules.common.functions

/**
 * A picture from the web, kept as a file: `fetch(url, path)`, then `onFetched: (path, info) => ...` with the path of a whole
 * picture and what `file` says about it ("PNG image data, 800 x 600, ..."), or with "" when there is none.
 * Asking again drops the earlier one, also when it is still on its way (Request).
 */
Request {
    id: root
    property string path: ""
    property list<string> options: ["--max-time", "15"] // for curl

    signal fetched(string path, string info)

    function fetch(url, path) {
        root.path = FileUtils.trimFileProtocol(path);
        root.ask(["bash", Quickshell.shellPath("scripts/images/fetch-picture.sh"), url, root.path, Config.options?.networking.userAgent ?? "", ...root.options]);
    }
    onAnswered: (text, code) => root.fetched(code === 0 ? root.path : "", text.trim())
}
