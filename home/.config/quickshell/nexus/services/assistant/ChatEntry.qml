import QtQuick

// One line of a chat with an agent.
QtObject {
    property string kind // user, answer, thought, step, approval, offer, link, notice
    property string text
    property string detail
    property string status // step: running, done, failed. approval: waiting, allowed, refused, expired. offer: waiting, done
    property string messageId
    property string stepKind
    property var options: []
    property var requestId
    property string url
    property var action: null // a button under a notice: { label, send } or { label, retry: true }
    property bool live: false // text is still arriving
}
