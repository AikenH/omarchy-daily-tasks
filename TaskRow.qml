import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// One task line: status badge, title, row actions, and - while selected - an
// inline detail block. Editing is owned by the panel so only one editor (title
// or detail) is open at a time.
Item {
  id: row

  property var task: null
  property bool selected: false
  property bool editing: false
  property bool detailEditing: false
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
  property string detailPlaceholder: "Click to add details…"
  property string detailEditHint: "Click to edit"
  property color statusColor: Commons.Color.muted
  property bool canMoveUp: false
  property bool canMoveDown: false
  // Panel-wide chords that must still work while an editor has focus.
  property var keyHandler: null
  property var detailKeyHandler: null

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
  signal detailEditRequested()
  signal detailTextEdited(string text)
  signal commitDetailEdit(string text)
  signal cancelDetailEdit()

  readonly property string detailText: task ? String(task.detail || "") : ""
  readonly property bool hasDetail: detailText.length > 0
  // The detail block belongs to the selected row and hides while the title is
  // being edited, so the row never shows two editors at once.
  readonly property bool detailVisible: row.selected && !row.editing && row.task !== null

  // Long titles wrap to at most three lines and the header grows with them;
  // short ones stay on the single 34px line.
  readonly property real titleHeight: (!row.editing && row.task) ? title.implicitHeight : 0
  readonly property real headerHeight: Math.max(Style.space(34), titleHeight + Style.space(12))
  implicitHeight: layout.implicitHeight
  implicitWidth: Style.space(220)
  objectName: task ? "todoRow-" + task.id : ""
  // Read-only for the panel/harness: whether the pointer is over the row.
  readonly property bool hovered: hover.containsMouse

  readonly property bool done: task ? task.done === true : false
  // Large surfaces read better with the theme's accent than a neutral
  // foreground wash: the accent is picked to stand off the popup in every
  // theme, while the alphas still follow the shell's state settings.
  readonly property color hoverFill: Util.alpha(accent, Style.hoverFillAlpha)
  readonly property color selectedFill: Util.alpha(accent, Style.selectedFillAlpha)
  // Mirrored to the panel so global chords stand aside while an input method is
  // composing into an editor.
  readonly property bool composing: editField.inputMethodComposing
  readonly property bool editorFocused: editField.activeFocus
  readonly property bool detailComposing: detailEdit.inputMethodComposing
  readonly property bool detailFocused: detailEdit.activeFocus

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

  Column {
    id: layout
    width: parent.width

    Item {
      id: header
      width: parent.width
      height: row.headerHeight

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

    Item {
      id: detailSection
      width: parent.width
      visible: row.detailVisible
      height: visible
        ? (row.detailEditing
          ? detailEditorRow.height + Style.space(8)
          : detailDisplayRow.height + Style.space(8))
        : 0

      Item {
        id: detailDisplayRow
        objectName: "todoDetail"
        visible: row.detailVisible && !row.detailEditing
        anchors.left: parent.left
        anchors.leftMargin: Style.space(36)
        anchors.right: parent.right
        anchors.rightMargin: Style.space(8)
        height: Math.max(detailGuide.implicitHeight, detailDisplayContent.implicitHeight)

        Text {
          id: detailGuide
          width: Style.space(10)
          anchors.left: parent.left
          anchors.top: parent.top
          textFormat: Text.PlainText
          text: ">"
          color: Util.alpha(row.foreground, 0.55)
          font.family: row.fontFamily
          font.pixelSize: Style.font.bodySmall
        }

        Column {
          id: detailDisplayContent
          anchors.left: detailGuide.right
          anchors.leftMargin: Style.space(6)
          anchors.right: parent.right
          anchors.top: parent.top
          spacing: Style.space(2)

          Text {
            id: detailValueText
            width: parent.width
            visible: row.hasDetail
            textFormat: Text.PlainText
            text: row.detailText
            wrapMode: Text.WordWrap
            maximumLineCount: 4
            elide: Text.ElideRight
            color: row.foreground
            font.family: row.fontFamily
            font.pixelSize: Style.font.bodySmall
          }

          Text {
            id: detailPlaceholder
            width: parent.width
            visible: !row.hasDetail
            textFormat: Text.PlainText
            text: row.detailPlaceholder
            elide: Text.ElideRight
            color: Util.alpha(row.foreground, 0.6)
            font.family: row.fontFamily
            font.pixelSize: Style.font.bodySmall
          }

          Text {
            id: detailEditHint
            width: parent.width
            visible: row.hasDetail
            textFormat: Text.PlainText
            text: row.detailEditHint
            horizontalAlignment: Text.AlignRight
            color: Util.alpha(row.foreground, 0.45)
            font.family: row.fontFamily
            font.pixelSize: Style.font.caption
          }
        }

        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: row.detailEditRequested()
        }
      }

      Item {
        id: detailEditorRow
        visible: row.detailVisible && row.detailEditing
        anchors.left: parent.left
        anchors.leftMargin: Style.space(36)
        anchors.right: parent.right
        anchors.rightMargin: Style.space(8)
        height: Math.min(Math.max(detailEdit.height, Style.space(20)), Style.space(132))

        Text {
          id: detailEditorGuide
          width: Style.space(10)
          anchors.left: parent.left
          anchors.top: parent.top
          textFormat: Text.PlainText
          text: ">"
          color: row.accent
          font.family: row.fontFamily
          font.pixelSize: Style.font.bodySmall
        }

        Flickable {
          id: detailScroll
          anchors.left: detailEditorGuide.right
          anchors.leftMargin: Style.space(6)
          anchors.right: parent.right
          anchors.top: parent.top
          anchors.bottom: parent.bottom
          contentWidth: width
          contentHeight: detailEdit.height
          clip: true
          interactive: contentHeight > height
          boundsBehavior: Flickable.StopAtBounds
          flickableDirection: Flickable.VerticalFlick

          TextEdit {
            id: detailEdit
            objectName: row.detailEditing ? "todoDetailEditor" : ""
            width: detailScroll.width
            height: Math.max(contentHeight, Style.space(20))
            textFormat: Text.PlainText
            wrapMode: TextEdit.Wrap
            selectByMouse: true
            persistentSelection: true
            color: row.foreground
            selectionColor: Util.alpha(row.accent, 0.35)
            selectedTextColor: row.foreground
            font.family: row.fontFamily
            font.pixelSize: Style.font.bodySmall

            onVisibleChanged: {
              if (!visible) return
              text = row.task ? String(row.task.detail || "") : ""
              forceActiveFocus()
              cursorPosition = text.length
            }

            onTextChanged: {
              if (!visible) return
              if (text.length > 4000) {
                var clipped = text.slice(0, 4000)
                text = clipped
                cursorPosition = clipped.length
                return
              }
              row.detailTextEdited(text)
            }

            Keys.onPressed: function(event) {
              if (row.detailKeyHandler && row.detailKeyHandler(event)) event.accepted = true
            }
          }
        }
      }
    }
  }
}
