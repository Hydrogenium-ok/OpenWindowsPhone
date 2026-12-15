pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtTest
import ".."

/*!
  End-to-end tests for the OWP OOBE wizard.

  Every test drives the real pages with synthetic mouse clicks, the same way
  a user would. Timing is never assumed: after an interaction the suite waits
  until the expected state actually appears, so a slow machine cannot turn a
  working UI into a failing test.
*/
TestCase {
    id: tc
    name: "OobeFlow"
    when: win.visible

    Window {
        id: win
        visible: true
        width: 432
        height: 930
        color: "#303030"

        Component {
            id: stackComponent

            StackView {
                width: 412
                height: 915
                anchors.centerIn: parent
                initialItem: LanguagePage {}

                // The suite drives functionality, not animation timing.
                // Without transitions a push/pop completes immediately, so
                // synthetic clicks are never swallowed by a page transition.
                pushEnter: Transition {}
                pushExit: Transition {}
                popEnter: Transition {}
                popExit: Transition {}
                replaceEnter: Transition {}
                replaceExit: Transition {}
            }
        }
    }

    // ---------------------------------------------------------------- helpers

    // StackView keeps the pages it has left in `children` (hidden), so a
    // search over the whole stack would find the invisible page's widgets
    // first. Only the page on screen is interesting.
    function onScreen(root) {
        if (root && root.currentItem !== undefined && root.currentItem !== null)
            return root.currentItem
        return root
    }

    function find(root, predicate) {
        root = onScreen(root)
        if (!root)
            return null
        if (predicate(root))
            return root
        const kids = root.children
        for (let i = 0; i < kids.length; ++i) {
            const hit = find(kids[i], predicate)
            if (hit)
                return hit
        }
        return null
    }

    function button(root, txt) {
        return find(root, function(o) {
            return o.text === txt && o.clicked !== undefined && o.height > 20
        })
    }

    function option(root, txt) {
        return find(root, function(o) {
            return o.label === txt && o.selected !== undefined
        })
    }

    function network(root, txt) {
        return find(root, function(o) {
            return o.ssid === txt && o.selected !== undefined
        })
    }

    function field(root, txt) {
        return find(root, function(o) {
            return o.label === txt && o.insert !== undefined
        })
    }

    function key(root, txt) {
        return find(root, function(o) {
            return o.label === txt && o.glyph !== undefined
        })
    }

    function glyphKey(root, name) {
        return find(root, function(o) { return o.glyph === name })
    }

    function dialog(root) {
        return find(root, function(o) {
            return o.open !== undefined && o.message !== undefined
        })
    }

    // Polls until `check()` holds; fails with a readable message otherwise.
    function until(check, what, timeout) {
        const limit = timeout === undefined ? 4000 : timeout
        let elapsed = 0
        while (!check() && elapsed < limit) {
            wait(50)
            elapsed += 50
        }
        verify(check(), "timed out waiting for " + what)
    }

    // Waits for a (possibly queued) page transition to finish: StackView
    // ignores input on the entering page while it is busy.
    function settle(stack) {
        until(function() { return !stack.busy }, "page transition")
        wait(50)
    }

    function goNext(stack, times) {
        for (let i = 0; i < times; ++i) {
            const before = stack.depth
            const btn = button(stack, "->")
            verify(btn, "forward button not found at depth " + before)
            mouseClick(btn)
            until(function() { return stack.depth === before + 1 },
                  "push to depth " + (before + 1))
            settle(stack)
        }
    }

    function init() {
        App.reset()
    }

    // ------------------------------------------------------------------ tests

    function test_1_language_and_navigation() {
        const stack = createTemporaryObject(stackComponent, win)
        verify(stack)
        compare(App.languageCode, "en")

        const russian = option(stack, "Русский")
        verify(russian, "language row not found")
        mouseClick(russian)
        until(function() { return App.languageCode === "ru" }, "language switch")
        compare(App.languageName, "Русский")

        goNext(stack, 1)
        compare(stack.depth, 2)
        compare(stack.currentItem.selectedNetwork, -1)
    }

    function test_2_wifi_skip_dialog() {
        const stack = createTemporaryObject(stackComponent, win)
        goNext(stack, 1)

        const skip = button(stack, "Skip")
        verify(skip, "skip button not found")

        mouseClick(skip)
        const dlg = dialog(stack)
        verify(dlg, "dialog not found")
        until(function() { return dlg.open }, "skip dialog to open")

        const no = button(stack, "No")
        verify(no, "No button not found")
        mouseClick(no)
        until(function() { return !dlg.open }, "skip dialog to close")
        compare(stack.depth, 2)
        compare(App.wifiSkipped, false)

        mouseClick(skip)
        until(function() { return dlg.open }, "skip dialog to reopen")

        const yes = button(stack, "Yes")
        verify(yes, "Yes button not found")
        mouseClick(yes)
        until(function() { return stack.depth === 3 }, "push to UserPage")
        settle(stack)
        compare(App.wifiSkipped, true)
    }

    function test_3_wifi_connect_and_keyboard() {
        const stack = createTemporaryObject(stackComponent, win)
        goNext(stack, 1)

        const row = network(stack, "OWP_Lab")
        verify(row, "network row not found")
        mouseClick(row)
        until(function() { return row.selected }, "network selection")

        goNext(stack, 1)
        compare(stack.depth, 3)
        compare(App.wifiSsid, "OWP_Lab")
        compare(App.wifiConnected, true)

        const user = field(stack, "Username")
        verify(user, "username field not found")
        mouseClick(user)
        until(function() { return user.active }, "username field focus")

        mouseClick(key(stack, "q"))
        mouseClick(key(stack, "w"))
        until(function() { return user.text === "qw" }, "typing q and w")

        // Shift latches exactly one uppercase character.
        mouseClick(glyphKey(stack, "shift"))
        mouseClick(key(stack, "e"))
        until(function() { return user.text === "qwE" }, "shifted E")

        mouseClick(glyphKey(stack, "backspace"))
        until(function() { return user.text === "qw" }, "backspace")

        // Switching the layout rebuilds the key rows: wait until the new
        // keys exist *and* the row has laid them out (before the first
        // layout pass every key still sits at x = 0, stacked on top of
        // each other).
        mouseClick(key(stack, "EN"))
        until(function() {
            const last = key(stack, "ъ")
            return last !== null && last.x > 0
        }, "RU layout")
        mouseClick(key(stack, "й"))
        until(function() { return user.text === "qwй" }, "cyrillic key")

        const pass = field(stack, "Password")
        verify(pass, "password field not found")
        mouseClick(pass)
        until(function() { return pass.active && !user.active }, "password focus")
        mouseClick(key(stack, "й"))
        until(function() { return pass.text === "й" }, "typing into password")
        compare(pass.shownText, "•")

        goNext(stack, 1)
        compare(stack.depth, 4)
        compare(App.username, "qwй")
        compare(App.password, "й")
    }

    function test_4_accent_changes_everywhere() {
        const stack = createTemporaryObject(stackComponent, win)
        goNext(stack, 3)
        compare(stack.depth, 4)

        App.selectAccent(5)
        compare(App.accentColor.toString().toLowerCase(), "#0050ef")

        const forward = button(stack, "->")
        verify(forward, "forward button not found")
        compare(forward.background.toString().toLowerCase(), "#0050ef")

        goNext(stack, 1)
        compare(stack.depth, 5)
    }

    function test_5_restart_oobe() {
        const stack = createTemporaryObject(stackComponent, win)
        App.username = "tester"
        App.password = "tester"
        goNext(stack, 4)
        compare(stack.depth, 5)

        // The security step requires an explicit choice; skip it here.
        const skip = find(stack, function(o) {
            return o.text === "Skip" && o.font !== undefined
        })
        verify(skip, "security skip card not found")
        mouseClick(skip)
        until(function() { return stack.depth === 6 }, "push to CompletePage")
        settle(stack)

        App.username = "tester"
        App.selectAccent(3)

        const done = find(stack, function(o) {
            return o.objectName === "forwardButton" && o.clicked !== undefined
        })
        verify(done, "checkmark button not found")
        mouseClick(done)
        until(function() { return stack.depth === 7 }, "push to the desktop")
        settle(stack)

        const restart = button(stack, "Restart OOBE")
        verify(restart, "restart button not found")
        mouseClick(restart)
        until(function() { return stack.depth === 1 }, "OOBE restart")
        compare(App.username, "")
        compare(App.accentIndex, 0)
        compare(App.languageCode, "en")
    }

    function test_6_back_and_forward_repeatedly() {
        const stack = createTemporaryObject(stackComponent, win)
        goNext(stack, 4)
        compare(stack.depth, 5)

        // Exercises repeated pushes and pops.
        for (let i = 0; i < 3; ++i) {
            const back = button(stack, "<-")
            verify(back, "back button not found")
            mouseClick(back)
            until(function() { return stack.depth === 4 }, "pop to ThemePage")
            settle(stack)

            const forward = button(stack, "->")
            verify(forward, "forward button not found")
            mouseClick(forward)
            until(function() { return stack.depth === 5 }, "push to CompletePage")
            settle(stack)
        }
        compare(stack.depth, 5)
    }
}
