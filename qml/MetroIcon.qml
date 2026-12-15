import QtQuick

/*!
  Windows Phone 8.1 (Metro) monochrome vector icon.

  Every glyph is drawn from outlines and simple geometry on a 24 × 24 grid
  with a 2 px stroke, so it stays crisp on any screen and never depends on an
  emoji font. Use `name` for the pictogram, `color` for the ink and `size` for
  the square edge length.

  Example:
      MetroIcon { name: "settings"; color: "#FFFFFF"; size: 22 }
*/
Item {
    id: root

    property string name: ""
    property color color: "#FFFFFF"
    property real size: 22

    implicitWidth: size
    implicitHeight: size
    width: size
    height: size

    onNameChanged: canvas.requestPaint()
    onColorChanged: canvas.requestPaint()
    onSizeChanged: canvas.requestPaint()

    Canvas {
        id: canvas
        anchors.fill: parent
        antialiasing: true

        onPaint: {
            var ctx = getContext("2d")
            var w = width
            var h = height
            var s = Math.min(w, h)

            ctx.setTransform(1, 0, 0, 1, 0, 0)
            ctx.clearRect(0, 0, w, h)
            if (s <= 0)
                return

            ctx.save()
            ctx.translate((w - s) / 2, (h - s) / 2)
            ctx.scale(s / 24, s / 24)
            ctx.strokeStyle = root.color
            ctx.fillStyle = root.color
            ctx.lineWidth = 2 * 24 / s
            ctx.lineCap = "round"
            ctx.lineJoin = "round"

            function line(x1, y1, x2, y2) {
                ctx.beginPath()
                ctx.moveTo(x1, y1)
                ctx.lineTo(x2, y2)
                ctx.stroke()
            }
            function poly(points, closed) {
                ctx.beginPath()
                ctx.moveTo(points[0], points[1])
                for (let i = 2; i < points.length; i += 2)
                    ctx.lineTo(points[i], points[i + 1])
                if (closed !== false)
                    ctx.closePath()
                ctx.stroke()
            }
            function rect(x, y, rw, rh) {
                ctx.beginPath()
                ctx.rect(x, y, rw, rh)
                ctx.stroke()
            }
            function circle(cx, cy, r) {
                ctx.beginPath()
                ctx.arc(cx, cy, r, 0, Math.PI * 2)
                ctx.stroke()
            }
            function dot(cx, cy, r) {
                ctx.beginPath()
                ctx.arc(cx, cy, r, 0, Math.PI * 2)
                ctx.fill()
            }
            function arc(cx, cy, r, a0, a1) {
                ctx.beginPath()
                ctx.arc(cx, cy, r, a0, a1)
                ctx.stroke()
            }
            function fillRect(x, y, rw, rh) {
                ctx.fillRect(x, y, rw, rh)
            }
            function arrowHead(x, y, angle) {
                var a = 2.4
                var l = 4.2
                line(x, y, x + Math.cos(angle + a) * l, y + Math.sin(angle + a) * l)
                line(x, y, x + Math.cos(angle - a) * l, y + Math.sin(angle - a) * l)
            }

            switch (root.name) {
            // ------------------------------------------------ navigation
            case "search":
                circle(10.5, 10.5, 6.5)
                line(15.3, 15.3, 20.5, 20.5)
                break
            case "back":
                line(20, 12, 6, 12)
                poly([6, 12, 13, 5], false)
                poly([6, 12, 13, 19], false)
                break
            case "forward":
                line(4, 12, 18, 12)
                poly([18, 12, 11, 5], false)
                poly([18, 12, 11, 19], false)
                break
            case "home":
                poly([3, 11, 12, 3, 21, 11], false)
                line(5, 10, 5, 21)
                line(19, 10, 19, 21)
                line(3, 21, 21, 21)
                rect(10, 15, 4, 6)
                break
            case "close":
                line(5, 5, 19, 19)
                line(19, 5, 5, 19)
                break
            case "check":
                poly([4, 12, 9, 17, 20, 6], false)
                break
            case "plus":
                line(12, 4, 12, 20)
                line(4, 12, 20, 12)
                break
            case "trash":
                line(4, 7, 20, 7)
                poly([9, 7, 9, 4, 15, 4, 15, 7], false)
                poly([6, 7, 6, 21, 18, 21, 18, 7], false)
                line(10, 11, 10, 17)
                line(14, 11, 14, 17)
                break
            case "edit":
                poly([4, 20, 5, 15, 16, 4, 20, 8, 9, 19], true)
                line(14, 6, 18, 10)
                break
            case "draw":
                poly([4, 20, 7, 13, 16, 4, 20, 8, 11, 17], true)
                poly([3, 22, 6, 19, 9, 22, 12, 19, 15, 22], false)
                break
            case "crop":
                line(7, 3, 7, 17)
                line(7, 17, 21, 17)
                line(3, 7, 17, 7)
                line(17, 7, 17, 21)
                break
            case "save":
                rect(4, 4, 16, 16)
                rect(7, 4, 10, 7)
                rect(7, 13, 10, 7)
                break
            case "refresh":
                arc(12, 12, 8, -Math.PI * 0.25, Math.PI * 1.25)
                arrowHead(6.34, 6.34, Math.PI * 1.25)
                break
            case "share":
                dot(18, 5, 2.5)
                dot(6, 12, 2.5)
                dot(18, 19, 2.5)
                line(8.2, 10.8, 15.8, 6.2)
                line(8.2, 13.2, 15.8, 17.8)
                break
            case "pin":
                circle(12, 9, 5)
                poly([8.4, 12.4, 12, 21, 15.6, 12.4], false)
                break
            case "unpin":
                circle(12, 9, 5)
                poly([8.4, 12.4, 12, 21, 15.6, 12.4], false)
                line(3, 3, 21, 21)
                break
            case "folder":
                poly([3, 5, 10, 5, 12, 7, 21, 7, 21, 19, 3, 19], true)
                break
            case "file":
                poly([5, 3, 14, 3, 19, 8, 19, 21, 5, 21], true)
                poly([14, 3, 14, 8, 19, 8], false)
                break
            case "copy":
                rect(8, 3, 12, 14)
                rect(4, 7, 12, 14)
                break
            case "paste":
                rect(5, 5, 14, 16)
                rect(9, 2, 6, 5)
                line(8, 12, 16, 12)
                line(8, 16, 14, 16)
                break
            case "keyboard":
                rect(2, 6, 20, 12)
                line(5, 10, 5.2, 10)
                line(8, 10, 8.2, 10)
                line(11, 10, 11.2, 10)
                line(14, 10, 14.2, 10)
                line(17, 10, 17.2, 10)
                line(6, 13, 6.2, 13)
                line(9, 13, 9.2, 13)
                line(12, 13, 12.2, 13)
                line(15, 13, 15.2, 13)
                line(18, 13, 18.2, 13)
                line(7, 15.5, 17, 15.5)
                break
            case "globe":
                circle(12, 12, 9)
                line(3, 12, 21, 12)
                ctx.beginPath()
                ctx.moveTo(12, 3)
                ctx.bezierCurveTo(6, 7, 6, 17, 12, 21)
                ctx.bezierCurveTo(18, 17, 18, 7, 12, 3)
                ctx.stroke()
                break

            // -------------------------------------------------- system
            case "wifi":
                arc(12, 19, 10, Math.PI * 1.2, Math.PI * 1.8)
                arc(12, 19, 7, Math.PI * 1.2, Math.PI * 1.8)
                arc(12, 19, 4, Math.PI * 1.2, Math.PI * 1.8)
                dot(12, 19, 1.3)
                break
            case "cellular":
                fillRect(3, 16, 3, 4)
                fillRect(7.5, 13, 3, 7)
                fillRect(12, 10, 3, 10)
                fillRect(16.5, 7, 3, 13)
                fillRect(21, 4, 1.5, 16)
                break
            case "bluetooth":
                poly([7, 7, 17, 17, 12, 21, 12, 3, 17, 7, 7, 17], false)
                break
            case "airplane":
                poly([12, 2, 14, 9, 22, 13, 22, 16, 14, 14, 14, 19,
                      17, 21, 17, 23, 12, 22, 7, 23, 7, 21, 10, 19,
                      10, 14, 2, 16, 2, 13, 10, 9], true)
                break
            case "battery":
                rect(3, 7, 16, 10)
                fillRect(19, 10, 2, 4)
                fillRect(5, 9, 6, 6)
                break
            case "flashlight":
                poly([9, 9, 9, 21, 15, 21, 15, 9], true)
                poly([7, 3, 17, 3, 15, 9, 9, 9], true)
                line(4, 6, 1.5, 6)
                line(20, 6, 22.5, 6)
                line(5, 12, 2.5, 13)
                line(19, 12, 21.5, 13)
                break
            case "nightlight":
                ctx.beginPath()
                ctx.moveTo(14, 3)
                ctx.bezierCurveTo(7, 4, 5, 9, 6, 14)
                ctx.bezierCurveTo(7, 19, 12, 22, 17, 20)
                ctx.bezierCurveTo(11, 19, 8, 15, 8, 11)
                ctx.bezierCurveTo(8, 7, 10, 4, 14, 3)
                ctx.closePath()
                ctx.fill()
                break
            case "rotation":
                ctx.save()
                ctx.translate(12, 12)
                ctx.rotate(Math.PI * 0.18)
                rect(-4, -8, 8, 16)
                line(-2, -5, 2, -5)
                ctx.restore()
                arc(12, 12, 10.5, Math.PI * 1.15, Math.PI * 1.9)
                arrowHead(7, 5.6, Math.PI * 1.9)
                break
            case "location":
                circle(12, 9, 5)
                poly([8.4, 12.4, 12, 21, 15.6, 12.4], false)
                break
            case "quiet":
                ctx.beginPath()
                ctx.moveTo(6, 17)
                ctx.quadraticCurveTo(8, 15, 8, 10)
                ctx.quadraticCurveTo(8, 5, 12, 5)
                ctx.quadraticCurveTo(16, 5, 16, 10)
                ctx.quadraticCurveTo(16, 15, 18, 17)
                ctx.closePath()
                ctx.stroke()
                line(10, 20.5, 14, 20.5)
                line(3, 3, 21, 21)
                break
            case "screenshot":
                poly([9, 3, 3, 3, 3, 9], false)
                poly([15, 3, 21, 3, 21, 9], false)
                poly([3, 15, 3, 21, 9, 21], false)
                poly([21, 15, 21, 21, 15, 21], false)
                break
            case "power":
                arc(12, 13, 7, -Math.PI * 0.32, Math.PI * 1.32)
                line(12, 3, 12, 12)
                break
            case "reboot":
                arc(12, 12, 8, -Math.PI * 0.15, Math.PI * 1.3)
                arrowHead(7.4, 5.2, Math.PI * 1.3)
                line(12, 3, 12, 8)
                break
            case "lock":
                rect(5, 10, 14, 11)
                arc(12, 10, 4, Math.PI, Math.PI * 2)
                line(8, 10, 8, 7)
                line(16, 10, 16, 7)
                dot(12, 14.5, 1.2)
                line(12, 15.5, 12, 18)
                break
            case "settings":
                circle(12, 12, 5.5)
                circle(12, 12, 2.2)
                for (let t = 0; t < 8; ++t) {
                    const ta = t * Math.PI / 4
                    line(12 + Math.cos(ta) * 6.4,
                         12 + Math.sin(ta) * 6.4,
                         12 + Math.cos(ta) * 9.2,
                         12 + Math.sin(ta) * 9.2)
                }
                break

            // ---------------------------------------------- apps/media
            case "phone":
                poly([4, 3, 8, 3, 10, 7, 8, 9, 15, 16, 17, 14,
                      21, 16, 21, 20, 18, 21, 12, 20, 4, 12,
                      3, 6, 4, 3], true)
                break
            case "mail":
                rect(3, 6, 18, 13)
                poly([3, 6, 12, 13, 21, 6], false)
                break
            case "browser":
                rect(3, 4, 18, 16)
                line(3, 8, 21, 8)
                dot(5.2, 6, 0.8)
                dot(7.8, 6, 0.8)
                dot(10.4, 6, 0.8)
                circle(12, 14, 3.5)
                line(8.5, 14, 15.5, 14)
                break
            case "store":
                poly([5, 8, 19, 8, 18, 21, 6, 21], true)
                arc(12, 8, 4, Math.PI, Math.PI * 2)
                break
            case "weather":
                circle(8, 8, 3.5)
                line(8, 2.5, 8, 4)
                line(8, 12, 8, 13.5)
                line(2.5, 8, 4, 8)
                line(12, 8, 13.5, 8)
                circle(7, 17, 3)
                circle(11.5, 15, 4)
                circle(16.5, 17, 3)
                line(4, 20, 20, 20)
                break
            case "music":
                dot(7, 18, 2.4)
                dot(17, 16, 2.4)
                line(9.4, 18, 9.4, 6)
                line(19.4, 16, 19.4, 4)
                line(9.4, 6, 19.4, 4)
                line(9.4, 10, 19.4, 8)
                break
            case "play":
                ctx.beginPath()
                ctx.moveTo(7, 4)
                ctx.lineTo(20, 12)
                ctx.lineTo(7, 20)
                ctx.closePath()
                ctx.fill()
                break
            case "pause":
                fillRect(6, 4, 4, 16)
                fillRect(14, 4, 4, 16)
                break
            case "next":
                ctx.beginPath()
                ctx.moveTo(5, 4)
                ctx.lineTo(15, 12)
                ctx.lineTo(5, 20)
                ctx.closePath()
                ctx.fill()
                fillRect(17, 4, 3, 16)
                break
            case "prev":
                ctx.beginPath()
                ctx.moveTo(19, 4)
                ctx.lineTo(9, 12)
                ctx.lineTo(19, 20)
                ctx.closePath()
                ctx.fill()
                fillRect(4, 4, 3, 16)
                break
            case "photos":
                rect(3, 5, 18, 14)
                dot(8, 10, 1.8)
                poly([4, 17, 10, 11, 14, 15, 17, 12, 20, 17], false)
                break
            case "camera":
                rect(3, 8, 18, 12)
                rect(8, 5, 8, 3)
                circle(12, 14, 4)
                break
            case "maps":
                poly([3, 6, 9, 3, 15, 6, 21, 3, 21, 18, 15, 21,
                      9, 18, 3, 21], true)
                line(9, 3, 9, 18)
                line(15, 6, 15, 21)
                break
            case "clock":
                circle(12, 12, 9)
                line(12, 12, 12, 6)
                line(12, 12, 16, 14)
                break
            case "alarm":
                circle(12, 13, 7)
                line(12, 13, 12, 8)
                line(12, 13, 15, 15)
                arc(6, 5, 3, Math.PI * 0.75, Math.PI * 1.75)
                arc(18, 5, 3, Math.PI * 1.25, Math.PI * 2.25)
                line(5, 20, 3, 22)
                line(19, 20, 21, 22)
                break
            case "timer":
                circle(12, 14, 7)
                line(12, 14, 12, 9)
                rect(10, 2, 4, 3)
                line(16.5, 6.5, 19.5, 3.5)
                break
            case "stopwatch":
                circle(12, 14, 7)
                line(12, 14, 12, 9)
                line(12, 14, 15, 16)
                line(12, 7, 12, 4)
                rect(10, 1.5, 4, 2.5)
                line(16.5, 8, 19.5, 5)
                break
            case "calculator":
                rect(5, 2, 14, 20)
                rect(7, 4, 10, 4)
                dot(8, 11, 0.9)
                dot(12, 11, 0.9)
                dot(16, 11, 0.9)
                dot(8, 14.5, 0.9)
                dot(12, 14.5, 0.9)
                dot(16, 14.5, 0.9)
                dot(8, 18, 0.9)
                dot(12, 18, 0.9)
                dot(16, 18, 0.9)
                break
            case "terminal":
                rect(3, 4, 18, 16)
                poly([6, 9, 9, 12, 6, 15], false)
                line(11, 15, 16, 15)
                break
            case "waydroid":
                arc(12, 13, 7, Math.PI, Math.PI * 2)
                line(5, 13, 5, 19)
                line(19, 13, 19, 19)
                line(5, 19, 19, 19)
                dot(9, 9.5, 0.9)
                dot(15, 9.5, 0.9)
                line(7, 5, 5, 2.5)
                line(17, 5, 19, 2.5)
                break

            // ---------------------------------------- extra Metro glyphs
            case "backspace":
                poly([8, 5, 3, 12, 8, 19, 21, 19, 21, 5], true)
                line(10, 9, 16, 15)
                line(16, 9, 10, 15)
                break
            case "up":
                line(12, 21, 12, 5)
                poly([5, 11, 12, 4, 19, 11], false)
                break
            case "down":
                line(12, 3, 12, 19)
                poly([5, 13, 12, 20, 19, 13], false)
                break
            case "grid":
                rect(4, 4, 6, 6)
                rect(14, 4, 6, 6)
                rect(4, 14, 6, 6)
                rect(14, 14, 6, 6)
                break
            case "fullscreen":
                poly([3, 9, 3, 3, 9, 3], false)
                poly([15, 3, 21, 3, 21, 9], false)
                poly([21, 15, 21, 21, 15, 21], false)
                poly([9, 21, 3, 21, 3, 15], false)
                break
            case "download":
                line(12, 3, 12, 16)
                poly([6, 11, 12, 17, 18, 11], false)
                line(4, 21, 20, 21)
                break
            case "eye":
                ctx.beginPath()
                ctx.moveTo(2, 12)
                ctx.quadraticCurveTo(12, 3, 22, 12)
                ctx.quadraticCurveTo(12, 21, 2, 12)
                ctx.closePath()
                ctx.stroke()
                circle(12, 12, 3)
                break
            case "eyeOff":
                ctx.beginPath()
                ctx.moveTo(2, 12)
                ctx.quadraticCurveTo(12, 3, 22, 12)
                ctx.quadraticCurveTo(12, 21, 2, 12)
                ctx.closePath()
                ctx.stroke()
                circle(12, 12, 3)
                line(3, 3, 21, 21)
                break
            case "clipboard":
                rect(5, 4, 14, 17)
                rect(9, 2, 6, 4)
                line(8, 10, 16, 10)
                line(8, 14, 14, 14)
                break
            case "return":
                poly([20, 5, 20, 13, 5, 13], false)
                poly([9, 9, 5, 13, 9, 17], false)
                break
            case "shift":
                poly([12, 3, 4, 11, 9, 11, 9, 20, 15, 20,
                      15, 11, 20, 11], true)
                break
            case "chevronDown":
                poly([5, 9, 12, 16, 19, 9], false)
                break
            case "chevronRight":
                poly([9, 5, 16, 12, 9, 19], false)
                break
            case "pattern":
                dot(5, 5, 1.2)
                dot(12, 5, 1.2)
                dot(19, 5, 1.2)
                dot(5, 12, 1.2)
                dot(12, 12, 1.2)
                dot(19, 12, 1.2)
                dot(5, 19, 1.2)
                dot(12, 19, 1.2)
                dot(19, 19, 1.2)
                line(5, 5, 12, 12)
                line(12, 12, 19, 5)
                line(12, 12, 12, 19)
                break
            case "menu":
                line(4, 6, 20, 6)
                line(4, 12, 20, 12)
                line(4, 18, 20, 18)
                break
            case "more":
                dot(5, 12, 1.5)
                dot(12, 12, 1.5)
                dot(19, 12, 1.5)
                break
            case "stop":
                fillRect(6, 6, 12, 12)
                break
            case "flash":
                ctx.beginPath()
                ctx.moveTo(13, 2)
                ctx.lineTo(6, 13)
                ctx.lineTo(11, 13)
                ctx.lineTo(9, 22)
                ctx.lineTo(18, 10)
                ctx.lineTo(13, 10)
                ctx.closePath()
                ctx.fill()
                break
            default:
                rect(4, 4, 16, 16)
                break
            }

            ctx.restore()
        }
    }
}
