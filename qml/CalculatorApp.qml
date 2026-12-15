pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts

/*!
  Windows Phone 8.1 style Calculator.

  A large right-aligned result display with the current expression above it
  and a flat Metro keypad. The whole window also accepts PC keyboard input.
*/
Rectangle {
    id: calculator

    property int topPadding: 0
    property string expression: ""
    property string display: "0"
    property real accumulator: 0
    property string pendingOperator: ""
    property bool replaceDisplay: true
    readonly property string errorText: App.tr("calculatorError", App.languageCode)

    color: "#000000"
    focus: true

    Keys.onPressed: function(event) {
        const text = String(event.text)
        if (text.length === 1 && "0123456789".indexOf(text) >= 0) {
            calculator.inputDigit(text)
            event.accepted = true
            return
        }

        switch (event.key) {
        case Qt.Key_Plus:
            calculator.chooseOperator("+")
            event.accepted = true
            break
        case Qt.Key_Minus:
            calculator.chooseOperator("−")
            event.accepted = true
            break
        case Qt.Key_Asterisk:
            calculator.chooseOperator("×")
            event.accepted = true
            break
        case Qt.Key_Slash:
            calculator.chooseOperator("÷")
            event.accepted = true
            break
        case Qt.Key_Period:
        case Qt.Key_Comma:
            calculator.inputDot()
            event.accepted = true
            break
        case Qt.Key_Return:
        case Qt.Key_Enter:
            calculator.equals()
            event.accepted = true
            break
        case Qt.Key_Backspace:
            calculator.backspace()
            event.accepted = true
            break
        case Qt.Key_Escape:
            calculator.clearAll()
            event.accepted = true
            break
        case Qt.Key_Percent:
            calculator.percent()
            event.accepted = true
            break
        default:
            break
        }
    }

    onVisibleChanged: {
        if (visible)
            calculator.forceActiveFocus()
    }

    // ------------------------------------------------------------------ logic
    function formatNumber(value) {
        if (!isFinite(value))
            return calculator.errorText
        const rounded = Math.round(value * 1e10) / 1e10
        if (Math.abs(rounded) >= 1e12)
            return rounded.toExponential(6)
        return String(rounded)
    }

    function currentValue() {
        const value = Number(calculator.display)
        return isNaN(value) ? 0 : value
    }

    function inputDigit(digit) {
        if (calculator.display === calculator.errorText)
            calculator.clearAll()
        if (calculator.replaceDisplay) {
            calculator.display = digit
            calculator.replaceDisplay = false
        } else if (calculator.display.length < 16) {
            if (calculator.display === "0")
                calculator.display = digit
            else
                calculator.display += digit
        }
    }

    function inputDot() {
        if (calculator.display === calculator.errorText)
            calculator.clearAll()
        if (calculator.replaceDisplay) {
            calculator.display = "0."
            calculator.replaceDisplay = false
        } else if (calculator.display.indexOf(".") === -1) {
            calculator.display += "."
        }
    }

    function toggleSign() {
        if (calculator.display === calculator.errorText || calculator.display === "0")
            return
        if (calculator.display.charAt(0) === "-")
            calculator.display = calculator.display.slice(1)
        else
            calculator.display = "-" + calculator.display
        calculator.replaceDisplay = false
    }

    function applyOperator(left, right, operator) {
        if (operator === "+")
            return left + right
        if (operator === "−")
            return left - right
        if (operator === "×")
            return left * right
        if (operator === "÷")
            return right === 0 ? NaN : left / right
        return right
    }

    function chooseOperator(operator) {
        if (calculator.display === calculator.errorText)
            return
        if (calculator.pendingOperator !== ""
                && !calculator.replaceDisplay) {
            const result = calculator.applyOperator(
                        calculator.accumulator, calculator.currentValue(),
                        calculator.pendingOperator)
            if (!isFinite(result)) {
                calculator.display = calculator.errorText
                calculator.expression = ""
                calculator.pendingOperator = ""
                calculator.replaceDisplay = true
                return
            }
            calculator.display = calculator.formatNumber(result)
        }

        calculator.accumulator = calculator.currentValue()
        calculator.pendingOperator = operator
        calculator.expression = calculator.display + " " + operator
        calculator.replaceDisplay = true
    }

    function equals() {
        if (calculator.pendingOperator === "")
            return
        const right = calculator.currentValue()
        const full = calculator.expression + " " + calculator.display + " ="
        const result = calculator.applyOperator(
                    calculator.accumulator, right, calculator.pendingOperator)
        calculator.expression = full
        calculator.display = calculator.formatNumber(result)
        calculator.accumulator = 0
        calculator.pendingOperator = ""
        calculator.replaceDisplay = true
    }

    function percent() {
        if (calculator.display === calculator.errorText)
            return
        calculator.display = calculator.formatNumber(
                    calculator.currentValue() / 100)
        calculator.replaceDisplay = true
    }

    function backspace() {
        if (calculator.display === calculator.errorText) {
            calculator.clearAll()
            return
        }
        if (calculator.replaceDisplay)
            return
        let next = calculator.display.slice(0, -1)
        if (next === "" || next === "-")
            next = "0"
        calculator.display = next
    }

    function clearAll() {
        calculator.display = "0"
        calculator.expression = ""
        calculator.accumulator = 0
        calculator.pendingOperator = ""
        calculator.replaceDisplay = true
    }

    // ================================================================= display
    Column {
        anchors.top: parent.top
        anchors.topMargin: calculator.topPadding + 16
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        spacing: 2

        Text {
            width: parent.width
            height: 24
            horizontalAlignment: Text.AlignRight
            verticalAlignment: Text.AlignBottom
            elide: Text.ElideLeft
            text: calculator.expression
            color: "#808080"
            font.family: Theme.fontFamily
            font.pixelSize: 14
        }

        Text {
            width: parent.width
            height: 72
            horizontalAlignment: Text.AlignRight
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideLeft
            text: calculator.display
            color: "#FFFFFF"
            font.family: Theme.fontFamilyLight
            font.pixelSize: 48
            font.weight: Font.Light
        }
    }

    // ================================================================== keypad
    GridLayout {
        id: keypad
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: calculator.topPadding + 140
        anchors.bottom: parent.bottom
        anchors.margins: 12
        columns: 4
        columnSpacing: 4
        rowSpacing: 4

        CalcButton {
            label: "C"
            Layout.fillWidth: true
            Layout.fillHeight: true
            onActivated: calculator.clearAll()
        }
        CalcButton {
            label: "backspace"
            Layout.fillWidth: true
            Layout.fillHeight: true
            onActivated: calculator.backspace()
        }
        CalcButton {
            label: "%"
            Layout.fillWidth: true
            Layout.fillHeight: true
            onActivated: calculator.percent()
        }
        CalcButton {
            label: "÷"
            Layout.fillWidth: true
            Layout.fillHeight: true
            onActivated: calculator.chooseOperator("÷")
        }

        CalcButton {
            label: "7"
            Layout.fillWidth: true
            Layout.fillHeight: true
            onActivated: calculator.inputDigit("7")
        }
        CalcButton {
            label: "8"
            Layout.fillWidth: true
            Layout.fillHeight: true
            onActivated: calculator.inputDigit("8")
        }
        CalcButton {
            label: "9"
            Layout.fillWidth: true
            Layout.fillHeight: true
            onActivated: calculator.inputDigit("9")
        }
        CalcButton {
            label: "×"
            Layout.fillWidth: true
            Layout.fillHeight: true
            onActivated: calculator.chooseOperator("×")
        }

        CalcButton {
            label: "4"
            Layout.fillWidth: true
            Layout.fillHeight: true
            onActivated: calculator.inputDigit("4")
        }
        CalcButton {
            label: "5"
            Layout.fillWidth: true
            Layout.fillHeight: true
            onActivated: calculator.inputDigit("5")
        }
        CalcButton {
            label: "6"
            Layout.fillWidth: true
            Layout.fillHeight: true
            onActivated: calculator.inputDigit("6")
        }
        CalcButton {
            label: "−"
            Layout.fillWidth: true
            Layout.fillHeight: true
            onActivated: calculator.chooseOperator("−")
        }

        CalcButton {
            label: "1"
            Layout.fillWidth: true
            Layout.fillHeight: true
            onActivated: calculator.inputDigit("1")
        }
        CalcButton {
            label: "2"
            Layout.fillWidth: true
            Layout.fillHeight: true
            onActivated: calculator.inputDigit("2")
        }
        CalcButton {
            label: "3"
            Layout.fillWidth: true
            Layout.fillHeight: true
            onActivated: calculator.inputDigit("3")
        }
        CalcButton {
            label: "+"
            Layout.fillWidth: true
            Layout.fillHeight: true
            onActivated: calculator.chooseOperator("+")
        }

        CalcButton {
            label: "±"
            Layout.fillWidth: true
            Layout.fillHeight: true
            onActivated: calculator.toggleSign()
        }
        CalcButton {
            label: "0"
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.columnSpan: 2
            onActivated: calculator.inputDigit("0")
        }
        CalcButton {
            label: "."
            Layout.fillWidth: true
            Layout.fillHeight: true
            onActivated: calculator.inputDot()
        }

        CalcButton {
            label: "="
            accent: true
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.columnSpan: 4
            Layout.preferredHeight: 58
            onActivated: calculator.equals()
        }
    }

    // ---------------------------------------------------------- inline button
    component CalcButton: Rectangle {
        id: button

        property string label: ""
        property bool accent: false
        signal activated()

        implicitWidth: 60
        implicitHeight: 44

        color: button.accent
               ? (buttonArea.pressed ? Qt.darker(App.accentColor, 1.25)
                                     : App.accentColor)
               : (buttonArea.pressed ? "#3A3A3A" : "#1A1A1A")

        Text {
            anchors.centerIn: parent
            visible: button.label !== "backspace"
            text: button.label
            color: "#FFFFFF"
            font.family: Theme.fontFamilyLight
            font.pixelSize: 26
            font.weight: Font.Light
        }

        MetroIcon {
            anchors.centerIn: parent
            visible: button.label === "backspace"
            name: "backspace"
            color: "#FFFFFF"
            size: 24
        }

        MouseArea {
            id: buttonArea
            anchors.fill: parent
            onClicked: button.activated()
        }
    }
}
