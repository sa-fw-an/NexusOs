import QtQuick
import QtTest
import "../../quickshell/nexus/modules/ii/background/widgets/place/place.js" as Place
import "place.cases.js" as Cases

TestCase { // the same cases as place.test.mjs, in Qt's own JavaScript engine
    name: "Place"
    function test_cases() {
        const r = Cases.run(Place);
        compare(r.failed.join("; "), "");
        verify(r.passed > 400);
    }
}
