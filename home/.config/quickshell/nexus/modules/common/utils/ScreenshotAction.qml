pragma ComponentBehavior: Bound
pragma Singleton
import qs.modules.common
import qs.modules.common.utils
import qs.modules.common.functions
import QtQuick
import Quickshell

Singleton {
    id: root

    enum Action {
        Copy,
        Edit,
        Search,
        CharRecognition,
        Record,
        RecordWithSound
    }

    property string imageSearchEngineBaseUrl: Config.options.search.imageSearch.imageSearchEngineBaseUrl
    property string fileUploadApiEndpoint: "https://uguu.se/upload" // dead (NXDOMAIN); only non-Lens engines still use it
    readonly property string lensSearchScriptPath: FileUtils.trimFileProtocol(`${Directories.scriptPath}/images/lens-search.sh`)

    function getCommand(x, y, width, height, screenshotPath, action, saveDir = "") {
        // Set command for action
        const rx = Math.round(x);
        const ry = Math.round(y);
        const rw = Math.round(width);
        const rh = Math.round(height);
        const cropBase = `magick '${StringUtils.shellSingleQuoteEscape(screenshotPath)}' `
            + `-crop ${rw}x${rh}+${rx}+${ry} +repage`
        const cropToStdout = `${cropBase} -`
        const cropInPlace = `${cropBase} '${StringUtils.shellSingleQuoteEscape(screenshotPath)}'`
        const cleanup = `rm '${StringUtils.shellSingleQuoteEscape(screenshotPath)}'`
        const slurpRegion = `${rx},${ry} ${rw}x${rh}`
        const uploadAndGetUrl = (filePath) => {
            return `curl -sF files[]=@'${StringUtils.shellSingleQuoteEscape(filePath)}' ${root.fileUploadApiEndpoint} | jq -r '.files[0].url'`
        }
        const annotationCommand = `${Config.options.regionSelector.annotation.useSatty ? "satty" : "swappy"} -f -`;
        switch (action) {
            case ScreenshotAction.Action.Copy:
                if (saveDir === "") {
                    // not saving the screenshot, just copy to clipboard
                    return ["bash", "-c", `${cropToStdout} | wl-copy && ${cleanup}`]
                }
                return [
                    "bash", "-c",
                    `mkdir -p '${StringUtils.shellSingleQuoteEscape(saveDir)}' && \
                    saveFileName="screenshot-$(date '+%Y-%m-%d_%H.%M.%S').png" && \
                    savePath='${StringUtils.shellSingleQuoteEscape(saveDir)}'"/$saveFileName" && \
                    ${cropToStdout} | tee >(wl-copy) > "$savePath" && \
                    ${cleanup}`
                ]

            case ScreenshotAction.Action.Edit:
                return ["bash", "-c", `${cropToStdout} | ${annotationCommand} && ${cleanup}`]
            case ScreenshotAction.Action.Search:
                if (root.imageSearchEngineBaseUrl.includes("lens.google.com")) {
                    // uguu.se, the upload host for uploadbyurl, is gone (NXDOMAIN, 2026-12), so
                    // Lens opened with no image. lens-search.sh has the browser post the crop to
                    // Lens itself (a curl upload opens without the picture); no third-party host
                    // sees the image. The crop is passed by path and deleted right after.
                    const lensScript = StringUtils.shellSingleQuoteEscape(root.lensSearchScriptPath)
                    return ["bash", "-c", `${cropInPlace} && bash '${lensScript}' '${StringUtils.shellSingleQuoteEscape(screenshotPath)}' `
                        + `|| notify-send -a 'Google Lens' 'Image search failed' 'Could not prepare the screenshot for Google Lens'; `
                        + `${cleanup}`]
                }
                return ["bash", "-c", `${cropInPlace} && xdg-open "${root.imageSearchEngineBaseUrl}$(${uploadAndGetUrl(screenshotPath)})" && ${cleanup}`]
            case ScreenshotAction.Action.CharRecognition:
                // an area with no text (or tesseract failing) put an empty string on the clipboard with no
                // word, and a failure left the crop behind in /tmp. Now: copy only real text, say so otherwise, always clean up.
                return ["bash", "-c", `${cropInPlace} && t=$(tesseract '${StringUtils.shellSingleQuoteEscape(screenshotPath)}' stdout -l $(tesseract --list-langs 2>/dev/null | awk 'NR>1{print $1}' | tr '\\n' '+' | sed 's/\\+$/\\n/') 2>/dev/null); `
                    + `if [ -n "$(printf '%s' "$t" | tr -d '[:space:]')" ]; then printf '%s' "$t" | wl-copy; `
                    // the first line shows what was copied (Omarchy omarchy-capture-text-extraction); escaped, as the body is markup
                    + `l=$(printf '%s\\n' "$t" | grep -m1 '[^[:space:]]' | cut -c1-100 | sed 's/&/\\&amp;/g; s/</\\&lt;/g; s/>/\\&gt;/g'); `
                    + `notify-send -a Shell -i edit-copy --hint=int:transient:1 -- 'Text copied' "$l"; `
                    + `else notify-send -a Shell -i edit-find 'No text found' 'Nothing readable in that area. The clipboard is unchanged.' --hint=int:transient:1; fi; `
                    + `${cleanup}`]
            case ScreenshotAction.Action.Record:
                return ["bash", "-c", `${Directories.recordScriptPath} --region '${slurpRegion}'`]
            case ScreenshotAction.Action.RecordWithSound:
                return ["bash", "-c", `${Directories.recordScriptPath} --region '${slurpRegion}' --sound`]
            default:
                console.warn("[Region Selector] Unknown snip action, skipping snip.");
                return;
        }
    }
}
