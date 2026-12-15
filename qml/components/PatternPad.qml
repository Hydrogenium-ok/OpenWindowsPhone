pragma ComponentBehavior: Bound
import QtQuick

/*!
  Windows Phone style 3 x 3 unlock pattern pad.

  The user drags across the dots; every visited dot is connected with a
  continuous accent line. When the finger/mouse is released the visited
  indices are emitted through `patternCompleted`.
*/
Item {
    id: root

    property color accentColor: "#0078D7"
    property bool interactive: true
    property var pattern: []

    signal patternCompleted(var pattern)

    readonly property real step: Math.min(width, height) / 3

    property var _current: []
    property bool _drawing: false
    property real _pointerX: 0
    property real _pointerY: 0

    function dotX(index) {
        return (index % 3 + 0.5) * step
    }

    function dotY(index) {
        return (Math.floor(index / 3) + 0.5) * step
    }

    function dotAt(x, y) {
        var radius = step * 0.34
        var best = -1
        var bestDistance = radius
        for (var i = 0; i < 9; ++i) {
            var dx = x - dotX(i)
            var dy = y - dotY(i)
            var distance = Math.sqrt(dx * dx + dy * dy)
            if (distance <= bestDistance) {
                bestDistance = distance
                best = i
            }
        }
        return best
    }

    function addDot(x, y) {
        var index = dotAt(x, y)
        if (index < 0 || _current.indexOf(index) >= 0)
            return
        var next = _current.slice()
        next.push(index)
        _current = next
        canvas.requestPaint()
    }

    function reset() {
        _current = []
        _drawing = false
        _pointerX = 0
        _pointerY = 0
        canvas.requestPaint()
    }

    Canvas {
        id: canvas
        anchors.fill: parent

        onPaint: {
            var ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)

            if (root._current.length > 0) {
                ctx.beginPath()
                ctx.moveTo(root.dotX(root._current[0]), root.dotY(root._current[0]))
                for (var i = 1; i < root._current.length; ++i)
                    ctx.lineTo(root.dotX(root._current[i]),
                               root.dotY(root._current[i]))
                if (root._drawing)
                    ctx.lineTo(root._pointerX, root._pointerY)
                ctx.lineWidth = Math.max(4, root.step * 0.08)
                ctx.lineCap = "round"
                ctx.lineJoin = "round"
                ctx.strokeStyle = root.accentColor
                ctx.stroke()
            }

            for (var d = 0; d < 9; ++d) {
                var selected = root._current.indexOf(d) >= 0
                ctx.beginPath()
                ctx.arc(root.dotX(d), root.dotY(d),
                        selected ? root.step * 0.13 : root.step * 0.1,
                        0, Math.PI * 2)
                ctx.fillStyle = selected ? root.accentColor : "#55FFFFFF"
                ctx.fill()
                ctx.lineWidth = 2
                ctx.strokeStyle = selected ? root.accentColor : "#88FFFFFF"
                ctx.stroke()
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.interactive
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor

        onPressed: function(mouse) {
            root._current = []
            root._drawing = true
            root._pointerX = mouse.x
            root._pointerY = mouse.y
            root.addDot(mouse.x, mouse.y)
            canvas.requestPaint()
        }

        onPositionChanged: function(mouse) {
            if (!pressed || !root._drawing)
                return
            root._pointerX = mouse.x
            root._pointerY = mouse.y
            root.addDot(mouse.x, mouse.y)
            canvas.requestPaint()
        }

        onReleased: root.finishGesture()
        onCanceled: root.finishGesture()
    }

    function finishGesture() {
        if (!_drawing)
            return
        _drawing = false
        canvas.requestPaint()
        var result = _current.slice()
        if (result.length > 0)
            patternCompleted(result)
    }
}
