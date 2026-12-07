import QtQuick

// Single-colour Silo mark for the bar: a play triangle over three slanted,
// slotted blocks, traced from Silo's app icon. Drawn in the bar's colour so it
// follows the theme like the other bar icons.
Item {
  id: root

  property color color: "white"
  property real iconSize: 16

  // The mark's own box, in the 512px icon's pixels.
  readonly property real artW: 132
  readonly property real artH: 430
  readonly property real aspectRatio: artW / artH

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
      ctx.scale(width / root.artW, height / root.artH)
      ctx.fillStyle = root.color

      // Play triangle
      ctx.beginPath()
      ctx.moveTo(0, 0)
      ctx.lineTo(125, 72)
      ctx.lineTo(0, 145)
      ctx.closePath()
      ctx.fill()

      // Three blocks rising to the right, each with a slot through it.
      var w = 132, h = 77, rise = 55, slope = rise / w
      var holeW = 50, holeH = 22
      for (var i = 0; i < 3; i++) {
        var top = 160 + i * 97
        ctx.beginPath()
        ctx.moveTo(0, top)
        ctx.lineTo(w, top - rise)
        ctx.lineTo(w, top - rise + h)
        ctx.lineTo(0, top + h)
        ctx.closePath()

        // Slot, wound the other way so it is cut out of the block.
        var hx = (w - holeW) / 2
        var hy = top - hx * slope + (h - holeH) / 2
        ctx.moveTo(hx, hy)
        ctx.lineTo(hx, hy + holeH)
        ctx.lineTo(hx + holeW, hy + holeH - holeW * slope)
        ctx.lineTo(hx + holeW, hy - holeW * slope)
        ctx.closePath()
        ctx.fill()
      }
    }
  }
}
