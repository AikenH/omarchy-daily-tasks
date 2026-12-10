import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// One task line: check circle, title, and the actions that appear while the
// row is selected. Editing is owned by the panel so only one line can be open
// at a time.
Item {
  id: row

  property var task: null
  property bool selected: false
  property bool editing: false
  property bool focusCue: false

  property color foreground: Commons.Color.popups.text
  property color accent: Commons.Color.accent
  property color urgent: Commons.Color.urgent
  property color muted: Commons.Color.muted
  property string fontFamily: Style.font.family
  property string moveLabel: ""
  property string pinLabel: ""
  property bool pinned: false
  property string status: "todo"
  property string statusLetter: ""
  property string deleteLabel: "Delete"
  property color statusColor: Commons.Color.muted
  property bool canMoveUp: false
  property bool canMoveDown: false
  // Panel-wide chords that must still work while this editor has focus.
  property var keyHandler: null

  signal selectRequested()
  signal toggleRequested()
  signal editRequested()
  signal removeRequested()
  signal moveRequested()
  signal pinRequested()
  signal moveUpRequested()
  signal moveDownRequested()
  signal commitEdit(string title)
  signal cancelEdit()

  // Long titles wrap to at most three lines and the row grows with them;
  // short ones stay on the single 34px line.
  readonly property real titleHeight: (!row.editing && row.task) ? title.implicitHeight : 0
  implicitHeight: Math.max(Style.space(34), titleHeight + Style.space(12))
  implicitWidth: Style.space(220)
  objectName: task ? "todoRow-" + task.id : ""
  // Read-only for the panel/harness: whether the pointer is over the row.
  // Nothing appears under the cursor on hover anymore, so the MouseArea's
  // own enter/leave is stable here.
  readonly property bool hovered: hover.containsMouse

  readonly property bool done: task ? task.done === true : false
  // Large surfaces read better with the theme's accent than a neutral
  // foreground wash: the accent is picked to stand off the popup in every
  // theme, while the alphas still follow the shell's state settings.
  readonly property color hoverFill: Util.alpha(accent, Style.hoverFillAlpha)
  readonly property color selectedFill: Util.alpha(accent, Style.selectedFillAlpha)
  // Mirrored to the panel so global chords stand aside while an IME is
  // composing into the inline editor.
  readonly property bool composing: editField.inputMethodComposing
  readonly property bool editorFocused: editField.activeFocus

  Rectangle {
    id: backdrop
    anchors.fill: parent
    radius: Style.cornerRadius
    color: row.selected
      ? row.selectedFill
      : (row.hovered ? row.hoverFill : "transparent")
    border.width: row.focusCue && row.selected ? Math.max(1, Style.normalBorderWidth) : 0
    border.color: row.accent

    Behavior on color {
      ColorAnimation { duration: Style.duration(120) }
    }
  }

  MouseArea {
    id: hover
    anchors.fill: parent
    acceptedButtons: Qt.LeftButton
    cursorShape: Qt.PointingHandCursor
    onClicked: row.selectRequested()
    onDoubleClicked: row.editRequested()
  }

  Rectangle {
    id: check
    width: Style.space(18)
    height: width
    radius: Style.space(4)
    anchors.left: parent.left
    anchors.leftMargin: Style.space(8)
    anchors.verticalCenter: parent.verticalCenter
    color: row.done ? row.statusColor : "transparent"
    border.width: Style.spacing.hairline
    border.color: row.done
      ? "transparent"
      : (row.status === "todo"
        ? Style.normalBorderFor(row.foreground, row.accent)
        : row.statusColor)

    Behavior on color {
      ColorAnimation { duration: Style.duration(120) }
    }

    Text {
      anchors.centerIn: parent
      textFormat: Text.PlainText
      visible: !row.done && row.status !== "todo" && row.statusLetter !== ""
      text: row.statusLetter
      color: row.statusColor
      font.family: row.fontFamily
      font.pixelSize: Style.font.caption
      font.bold: true
    }

    OpticalGlyph {
      anchors.centerIn: parent
      width: Style.space(12)
      height: Style.space(12)
      paintedSize: Style.space(11)
      text: "󰄲"
      color: Commons.Color.popups.background
      fontFamily: row.fontFamily
      visible: row.done
    }

    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: row.toggleRequested()
    }
  }

  Text {
    id: title
    visible: !row.editing
    anchors.left: check.right
    anchors.leftMargin: Style.space(10)
    anchors.right: row.pinned ? pinnedMark.left : actions.left
    anchors.rightMargin: Style.space(8)
    anchors.verticalCenter: parent.verticalCenter
    textFormat: Text.PlainText
    text: row.task ? row.task.title : ""
    wrapMode: Text.WordWrap
    maximumLineCount: 3
    elide: Text.ElideRight
    color: row.done ? row.muted : row.foreground
    font.family: row.fontFamily
    font.pixelSize: Style.font.body
    font.strikeout: row.done
  }

  OpticalGlyph {
    id: pinnedMark
    objectName: "todoPinned"
    visible: row.pinned
    anchors.right: actions.left
    anchors.rightMargin: Style.space(4)
    anchors.verticalCenter: parent.verticalCenter
    width: Style.space(14)
    height: Style.space(14)
    paintedSize: Style.space(12)
    text: "󰐃"
    color: row.accent
    fontFamily: row.fontFamily
  }

  Row {
    id: actions
    objectName: "todoActions"
    anchors.right: parent.right
    anchors.rightMargin: Style.space(4)
    anchors.verticalCenter: parent.verticalCenter
    spacing: Style.space(2)
    width: visible ? implicitWidth : 0
    // The trash stays on every row so deletion is always discoverable. The
    // other controls appear only while the row is selected; showing them on
    // hover put them under the cursor, which flickered forever.
    visible: !row.editing

    Item {
      id: upAction
      objectName: "todoUp"
      width: Style.space(18)
      height: Style.space(22)
      visible: row.selected
      opacity: row.canMoveUp ? 1 : 0.3

      OpticalGlyph {
        anchors.centerIn: parent
        width: Style.space(13)
        height: Style.space(13)
        paintedSize: Style.space(11)
        text: "󰅃"
        color: upHover.containsMouse ? row.foreground : row.muted
        fontFamily: row.fontFamily
      }

      MouseArea {
        id: upHover
        anchors.fill: parent
        enabled: row.canMoveUp
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: row.moveUpRequested()
      }
    }

    Item {
      id: downAction
      objectName: "todoDown"
      width: Style.space(18)
      height: Style.space(22)
      visible: row.selected
      opacity: row.canMoveDown ? 1 : 0.3

      OpticalGlyph {
        anchors.centerIn: parent
        width: Style.space(13)
        height: Style.space(13)
        paintedSize: Style.space(11)
        text: "󰅀"
        color: downHover.containsMouse ? row.foreground : row.muted
        fontFamily: row.fontFamily
      }

      MouseArea {
        id: downHover
        anchors.fill: parent
        enabled: row.canMoveDown
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: row.moveDownRequested()
      }
    }

    Item {
      id: pinAction
      objectName: "todoPin"
      width: pinText.implicitWidth + Style.space(8)
      height: Style.space(22)
      visible: row.selected && !row.done

      Text {
        id: pinText
        anchors.centerIn: parent
        textFormat: Text.PlainText
        text: row.pinLabel
        color: pinHover.containsMouse ? row.foreground : row.muted
        font.family: row.fontFamily
        font.pixelSize: Style.font.caption
      }

      MouseArea {
        id: pinHover
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: row.pinRequested()
      }
    }

    Item {
      id: moveAction
      objectName: "todoMove"
      width: moveText.implicitWidth + Style.space(8)
      height: Style.space(22)
      visible: row.selected && !row.done

      Text {
        id: moveText
        anchors.centerIn: parent
        textFormat: Text.PlainText
        text: row.moveLabel
        color: moveHover.containsMouse ? row.foreground : row.muted
        font.family: row.fontFamily
        font.pixelSize: Style.font.caption
      }

      MouseArea {
        id: moveHover
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: row.moveRequested()
      }
    }

    Item {
      id: deleteButton
      objectName: "todoDelete"
      width: Style.space(22)
      height: Style.space(22)

      OpticalGlyph {
        anchors.centerIn: parent
        width: Style.space(14)
        height: Style.space(14)
        paintedSize: Style.space(12)
        text: "󰆴"
        color: deleteHover.containsMouse ? row.urgent : row.muted
        fontFamily: row.fontFamily
      }

      MouseArea {
        id: deleteHover
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: row.removeRequested()
      }

      PanelToolTip {
        visible: deleteHover.containsMouse
        text: row.deleteLabel
      }
    }
  }

  TextField {
    id: editField
    objectName: row.editing ? "todoEditor" : ""
    visible: row.editing
    anchors.left: check.right
    anchors.leftMargin: Style.space(6)
    anchors.right: parent.right
    anchors.rightMargin: Style.space(6)
    anchors.verticalCenter: parent.verticalCenter
    foreground: row.foreground
    accent: row.accent
    font.family: row.fontFamily
    verticalPadding: Style.space(3)

    // Focusing from visible is explicit and runs once per edit, with no
    // timer in between. Composition is left alone until the IME commits it.
    onVisibleChanged: {
      if (!visible) return
      text = row.task ? row.task.title : ""
      forceActiveFocus()
      selectAll()
    }

    // Return is caught here rather than left to `accepted`: a TextField
    // emits that without consuming the key, and the list under it would
    // toggle the row on the same press.
    Keys.onReturnPressed: function(event) {
      if (inputMethodComposing) return
      row.commitEdit(text)
      event.accepted = true
    }

    Keys.onEnterPressed: function(event) {
      if (inputMethodComposing) return
      row.commitEdit(text)
      event.accepted = true
    }

    Keys.onPressed: function(event) {
      // Tab accepts the rename and hands focus back to the panel. Composition
      // finishes first; the editor simply stays open for another key.
      if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
        if (inputMethodComposing) {
          event.accepted = true
          return
        }
        row.commitEdit(text)
        event.accepted = true
        return
      }
      if (row.keyHandler && row.keyHandler(event)) {
        event.accepted = true
        return
      }
      if (event.key !== Qt.Key_Escape) return
      if (inputMethodComposing) return
      row.cancelEdit()
      event.accepted = true
    }
  }
}
