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
        const cropInPlace = `${cropBase} '${StringUtils.shellSingleQuoteEscape(screenshotPath)}'`
        const shot = `'${StringUtils.shellSingleQuoteEscape(screenshotPath)}'`
        const failed = `"$HOME/.local/bin/nexus-do" --say "The screenshot failed" "It was not saved or not copied."`
        const cleanup = `rm -f '${StringUtils.shellSingleQuoteEscape(screenshotPath)}'`
        const slurpRegion = `${rx},${ry} ${rw}x${rh}`
        const uploadAndGetUrl = (filePath) => {
            return `curl -s --connect-timeout 10 --speed-limit 100 --speed-time 30 -F files[]=@'${StringUtils.shellSingleQuoteEscape(filePath)}' ${root.fileUploadApiEndpoint} | jq -r '.files[0].url // empty'`
        }
        const annotationCommand = `${Config.options.regionSelector.annotation.useSatty ? "satty" : "swappy"} -f -`;
        switch (action) {
            case ScreenshotAction.Action.Copy:
                if (saveDir === "") {
                    // not saving the screenshot, just copy to clipboard
                    // cropped to a file first: a failed crop must not empty the clipboard
                    return ["bash", "-c", `${cropInPlace} && wl-copy --type image/png < ${shot} || ${failed}; ${cleanup}`]
                }
                return [
                    "bash", "-c",
                    // mktemp's name makes a second picture in the same second a second file
                    `d='${StringUtils.shellSingleQuoteEscape(saveDir)}'; mkdir -p "$d" && ${cropInPlace} && p="$d/Screenshot_$(date '+%Y-%m-%d_%H.%M.%S')" && \
                    { [ ! -e "$p.png" ] || p=$(mktemp -u "$p-XXX"); } && cp -- ${shot} "$p.png.part" && mv -- "$p.png.part" "$p.png" && \
                    wl-copy --type image/png < ${shot} || { rm -f -- "$p.png.part"; ${failed}; }; ${cleanup}`
                ]

            case ScreenshotAction.Action.Edit:
                return ["bash", "-c", `if ! command -v ${annotationCommand.split(" ")[0]} >/dev/null; then "$HOME/.local/bin/nexus-do" --say "Couldn't edit the screenshot" "${annotationCommand.split(" ")[0]} isn't installed."; `
                    + `elif ${cropInPlace}; then ${annotationCommand} < ${shot}; else ${failed}; fi; ${cleanup}`]
            case ScreenshotAction.Action.Search:
                if (root.imageSearchEngineBaseUrl.includes("lens.google.com")) {
                    // uguu.se, the upload host for uploadbyurl, is gone, so
                    // Lens opened with no image. lens-search.sh has the browser post the crop to
                    // Lens itself (a curl upload opens without the picture); no third-party host
                    // sees the image. The crop is passed by path and deleted right after.
                    const lensScript = StringUtils.shellSingleQuoteEscape(root.lensSearchScriptPath)
                    return ["bash", "-c", `${cropInPlace} && bash '${lensScript}' '${StringUtils.shellSingleQuoteEscape(screenshotPath)}' `
                        + `|| notify-send -a 'Google Lens' 'Image search failed' 'Could not prepare the screenshot for Google Lens'; `
                        + `${cleanup}`]
                }
                return ["bash", "-c", `${cropInPlace} && u=$(${uploadAndGetUrl(screenshotPath)}) && [ -n "$u" ] && xdg-open "${root.imageSearchEngineBaseUrl}$u" `
                    + `|| "$HOME/.local/bin/nexus-do" --say "Image search failed" "The picture could not be uploaded. Check the connection."; ${cleanup}`]
            case ScreenshotAction.Action.CharRecognition:
                // an area with no text (or tesseract failing) put an empty string on the clipboard with no
                // word, and a failure left the crop behind in /tmp. Now: copy only real text, say so otherwise, always clean up.
                return ["bash", "-c", `${cropInPlace} && { q=$(zbarimg -q --raw -Sdisable -Sqrcode.enable ${shot} 2>/dev/null); if [ -n "$q" ]; then printf '%s' "$q" | wl-copy; `
                    // a QR code goes before the text around it; barcodes are left out, text can look like one (Omarchy omarchy-capture-qr)
                    + `notify-send -a Shell -i edit-copy --hint=int:transient:1 -- 'QR code copied' 'What it says is on the clipboard.'; ${cleanup}; exit; fi; }; `
                    + `t=$(tesseract '${StringUtils.shellSingleQuoteEscape(screenshotPath)}' stdout -l $(tesseract --list-langs 2>/dev/null | awk 'NR>1{print $1}' | tr '\\n' '+' | sed 's/\\+$/\\n/') 2>/dev/null); `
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
