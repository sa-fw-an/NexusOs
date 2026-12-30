pragma ComponentBehavior: Bound
import QtQuick
import qs.modules.common.functions
import qs.modules.common.utils
import qs.services

GCloudApi {
    id: root

    property list<string> pendingStrings
    property bool setupReady: false
    readonly property bool preparationReady: GoogleCloud.tokenReady && setupReady

    function translateStrings(strings: list<string>) {
        GoogleCloud.load();
        root.setupReady = false;
        root.pendingStrings = strings;
        root.state = GCloudApi.State.Preparing;
        root.setupReady = true;
    }

    onPreparationReadyChanged: {
        if (!preparationReady) return;
        root.state = GCloudApi.State.Processing;

        const targetLang = Translation.languageCode;
        const payload = {
            "targetLanguageCode": targetLang,
            "contents": root.pendingStrings,
            "mimeType": "text/plain"
        };


        var seq = [];
        seq.push([ //
            "bash", "-c", //
            `exec curl -sL --connect-timeout 10 --max-time 60 -X POST \
-H @<(printf 'Authorization: Bearer %s\\n' "$GCLOUD_TOKEN") \
-H "x-goog-user-project: ${GoogleCloud.projectId}" \
-H "Content-Type: application/json" \
--data-binary @<(printf %s "$PAYLOAD") \
"https://translation.googleapis.com/v3/projects/${GoogleCloud.projectId}:translateText"`
        ]);

        seq.push(((out) => {
            root.handleApiOutput(out);
        }));

        multiproc.environment = ({ GCLOUD_TOKEN: GoogleCloud.token, PAYLOAD: JSON.stringify(payload) }); // not as arguments: every user can read those
        multiproc.runSequence(seq);
    }

    MultiTurnProcess {
        id: multiproc
    }
}
