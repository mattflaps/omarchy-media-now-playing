import QtQuick

// Single-colour Jellyfin-style mark for the bar: a rounded arch with a smaller
// solid arch inside. Drawn in the bar's colour so it follows the theme.
Item {
  id: root

  property color color: "white"
  property real iconSize: 16
  readonly property real aspectRatio: 1.15

  implicitHeight: iconSize
  implicitWidth: iconSize * aspectRatio
  width: implicitWidth
  height: implicitHeight

  onColorChanged: canvas.requestPaint()

  Canvas {
    id: canvas
    anchors.fill: parent
    antialiasing: true
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint: {
      var ctx = getContext("2d")
      ctx.reset()
      if (width <= 0 || height <= 0) return
      ctx.scale(width / 115, height / 100)
      ctx.fillStyle = root.color

      // Outer arch with an arch-shaped hole, then the small inner arch.
      ctx.beginPath()
      ctx.moveTo(57.5, 0)
      ctx.bezierCurveTo(40, 0, -8, 82, 4, 95)
      ctx.bezierCurveTo(14, 104, 101, 104, 111, 95)
      ctx.bezierCurveTo(123, 82, 75, 0, 57.5, 0)
      ctx.closePath()
      ctx.moveTo(57.5, 17)
      ctx.bezierCurveTo(70, 17, 102, 75, 95, 83)
      ctx.bezierCurveTo(89, 89, 26, 89, 20, 83)
      ctx.bezierCurveTo(13, 75, 45, 17, 57.5, 17)
      ctx.closePath()
      ctx.fill()

      ctx.beginPath()
      ctx.moveTo(57.5, 38)
      ctx.bezierCurveTo(50, 38, 32, 70, 36, 74)
      ctx.bezierCurveTo(40, 78, 75, 78, 79, 74)
      ctx.bezierCurveTo(83, 70, 65, 38, 57.5, 38)
      ctx.closePath()
      ctx.fill()
    }
  }
}
