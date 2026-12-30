pragma ComponentBehavior: Bound
import QtQuick
import qs.modules.common.request

Request {
    id: proc

    signal finished(string output)

    property list<var> sequence: []
    property int index: 0

    // Runs a sequence of command and functions
    function runSequence(seq) {
        if (seq.length == 0)
            return;
        cancel(); // what the stopped run still says is not for the new sequence
        sequence = seq;
        index = -1;
        step();
    }

    function step(output) {
        index++;
        if (index >= sequence.length) {
            finished(output);
            return;
        }
        const nextItem = sequence[index];
        if (typeof nextItem === "function") {
            const nextOutput = nextItem(output);
            step(nextOutput);
        } else {
            // If empty command then not set; this allows setting it with previous function
            ask(nextItem.length > 0 ? nextItem : undefined);
        }
    }

    onAnswered: text => proc.step(text)
}
