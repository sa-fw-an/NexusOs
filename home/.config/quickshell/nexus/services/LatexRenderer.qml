pragma Singleton
pragma ComponentBehavior: Bound

import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Renders LaTeX snippets with MicroTeX.
 * For every request:
 *   1. Hash it
 *   2. Check if the hash is already processed
 *   3. If not, render it with MicroTeX and mark as processed
 */
Singleton {
    id: root
    
    readonly property var renderPadding: 4 // This is to prevent cutoff in the rendered images

    property list<string> processedHashes: []
    property var processedExpressions: ({})
    property var renderedImagePaths: ({})
    property string microtexBinaryDir: "/opt/MicroTeX"
    property string microtexBinaryName: "LaTeX"
    property string latexOutputPath: Directories.latexOutput

    signal renderFinished(string hash, string imagePath)

    /**
    * Requests rendering of a LaTeX expression.
    * Returns the [hash, isNew]
    */
    function requestRender(expression) {
        // 1. Hash it and initialize necessary variables
        const hash = Qt.md5(`${expression}\n${Appearance.colors.colOnLayer1}\n${Appearance.font.pixelSize.normal}`) // both are in the picture: another theme needs another one
        const imagePath = `${latexOutputPath}/${hash}.svg`
        
        // 2. Check if the hash is already processed
        if (processedHashes.includes(hash)) {
            if (root.renderedImagePaths[hash]) renderFinished(hash, imagePath)
            return [hash, false]
        } else {
            root.processedHashes.push(hash)
            root.processedExpressions[hash] = expression
        }

        // 3. If not, render it with MicroTeX and mark as processed
        renderer.createObject(root, { hash: hash, output: imagePath, expression: expression })
        return [hash, true]
    }

    // the formula is an argument, never code: it comes from the AI's answer
    Component {
        id: renderer
        Process {
            id: proc
            required property string hash
            required property string output
            required property string expression
            running: true
            command: ["timeout", "-k", "2", "20", "bash", "-c", 'cd "$1" 2>/dev/null && exec "./$2" "${@:3}"', "latex", root.microtexBinaryDir, root.microtexBinaryName,
                "-headless", `-input=${proc.expression}`, `-output=${proc.output}`, `-textsize=${Appearance.font.pixelSize.normal}`,
                `-padding=${root.renderPadding}`, `-foreground=${Appearance.colors.colOnLayer1}`, "-maxwidth=0.85"]
            onExited: exitCode => {
                if (exitCode === 0) { // else the text stays as it is
                    root.renderedImagePaths[proc.hash] = proc.output;
                    root.renderFinished(proc.hash, proc.output);
                }
                proc.destroy();
            }
        }
    }
}
