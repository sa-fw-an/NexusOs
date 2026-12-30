import QtQuick;

/**
 * Represents a message in an AI conversation. Largely follows the OpenAI API message structure.
 */
QtObject {
    property string role
    property string content
    property string rawContent
    property string fileMimeType
    property string fileUri
    property string localFilePath
    property string model
    property bool thinking: true
    property bool done: false
    property var annotations: []
    property var annotationSources: []
    property list<string> searchQueries: []
    property string functionName
    property var functionCall
    property string functionResponse
    property bool functionPending: false
    property bool visibleToUser: true
    property bool saved: true // false: only shown, not written to a chat file
    property var request: null // what the model asks to do, as it is shown and as it is done: { name, title, text, note, command | key, value }
    property string requestState // waiting | allowed | refused
    property var extra: ({}) // fields of a saved chat that this version does not know: saved again as they were
}
