import QtQuick
import QtTest

import StatusQ
import shared.status

// Typing and paste latency of the chat input, with and without Status links
// in the draft. Each case is timed over a few runs, each in a fresh input;
// the median per keystroke (or per paste) is printed as
// "BENCH-CHATTEXTAREA <case> <ms>". A keystroke counts its highlighting,
// which runs queued after it, and anything it triggers in the next frame.
//
// When the input shows inline links, the draft's links resolve the
// moment they appear, so the after-run includes converting them.
Item {
    id: root
    width: 600
    height: 400

    readonly property var links: [
        "https://status.app/c/G00AAGS2#zQ3shZeEJqTC1xhGUjxuS4rtHSrhJ8vUYp64v6qWkLpvdy9L9",
        "https://status.app/cc/G-EAAAh#zQ3shZeEJqTC1xhGUjxuS4rtHSrhJ8vUYp64v6qWkLpvdy9L9",
        "https://status.app/c/G8EAAIQX#zQ3shYSHp7GoiXaauJMnDcjwU2yNjdzpXLosAWapPS4CFxc11",
        "https://status.app/cc/G8EAAAQ#zQ3shYSHp7GoiXaauJMnDcjwU2yNjdzpXLosAWapPS4CFxc11",
        "https://status.app/c/GwkAAOQ#zQ3shRtpmQBpR4Tk7HJQ6YsBtHGtS3hCDkbHvWEUWJAWb7Hb6"
    ]
    readonly property string sentence: "The quick brown fox jumps over the lazy dog, then naps. "
    readonly property var resolved: {
        const result = {}
        root.links.forEach((url, i) => result[url] = {
            title: "Community " + i, path: [{text: "# general"}], trailingIcons: []
        })
        return result
    }

    Component {
        id: inputComponent
        ChatTextArea {
            anchors.fill: parent
            spellCheckEnabled: false
            characterLimit: 20000
        }
    }

    TestCase {
        id: testCase
        name: "BenchChatTextArea"
        when: windowShown

        readonly property int runs: 5

        function draft(kind) {
            if (kind === "plain")
                return root.sentence.repeat(4)
            if (kind === "typical")
                return root.sentence + root.links[0] + " " + root.sentence
            // long: about 3000 characters, five links spread through it
            let text = ""
            for (let i = 0; i < 5; ++i)
                text += root.sentence.repeat(10) + root.links[i] + "\n"
            return text
        }

        function makeInput(text) {
            const input = createTemporaryObject(inputComponent, root)
            if ("inlineLinks" in input) {
                input.inlineLinksEnabled = true
                input.inlineLinks = root.resolved
            }
            input.loadText(text)
            input.forceActiveFocus()
            wait(50)
            return input
        }

        function median(values) {
            const sorted = values.slice().sort((a, b) => a - b)
            return sorted[Math.floor(sorted.length / 2)]
        }

        function report(name, values) {
            console.log("BENCH-CHATTEXTAREA", name, median(values).toFixed(3))
        }

        // Keystrokes at `position` (a function of the input), each settled.
        function timeTyping(kind, position, keys) {
            const values = []
            for (let run = 0; run < runs; ++run) {
                const input = makeInput(draft(kind))
                input.cursorPosition = position(input)
                const start = Date.now()
                for (let i = 0; i < keys; ++i) {
                    keyClick(i % 7 === 6 ? Qt.Key_Space : Qt.Key_A + (i % 26))
                    wait(0)
                }
                values.push((Date.now() - start) / keys)
                input.destroy()
            }
            return values
        }

        function timePaste(text) {
            const values = []
            for (let run = 0; run < runs; ++run) {
                const input = makeInput(draft("typical"))
                input.cursorPosition = input.length
                ClipboardUtils.setText(text)
                const start = Date.now()
                for (let i = 0; i < 10; ++i) {
                    input.pasteText()
                    wait(0)
                }
                values.push((Date.now() - start) / 10)
                input.destroy()
            }
            return values
        }

        function test_typing() {
            report("type_end_plain", timeTyping("plain", input => input.length, 60))
            report("type_end_typical", timeTyping("typical", input => input.length, 60))
            report("type_end_long", timeTyping("long", input => input.length, 60))
            report("type_middle_long", timeTyping("long", input => Math.floor(input.length / 2), 60))
            // right after the first link
            report("type_next_to_link", timeTyping("typical", input => root.sentence.length
                                                    + (input.text.includes("￼") ? 1 : root.links[0].length), 60))
        }

        function test_paste() {
            report("paste_1_link", timePaste(" " + root.links[0] + " "))
            report("paste_5_links", timePaste(" " + root.links.join(" and ") + " "))
        }

        function test_caret() {
            const values = []
            for (let run = 0; run < runs; ++run) {
                const input = makeInput(draft("long"))
                input.cursorPosition = 0
                const start = Date.now()
                for (let i = 0; i < 200; ++i) {
                    keyClick(Qt.Key_Right)
                    wait(0)
                }
                values.push((Date.now() - start) / 200)
                input.destroy()
            }
            report("caret_right_long", values)
        }
    }
}
