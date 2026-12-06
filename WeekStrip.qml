import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// A Monday-based week of day tiles with the panel's title and selected date.
// The parent supplies the width; implicitHeight follows the content so the
// panel column can lay this out like any other block.
Item {
  id: strip

  required property string selectedDay
  required property string todayDay
  required property var locale
  required property var strings
  required property var eventDays

  signal daySelected(string day)
  signal weekRequested(int delta)
  signal searchRequested()

  // The panel's KeyboardPanel content holder sets LayoutMirroring for RTL
  // languages and lets children inherit it. Chevrons swap independently so
  // "previous" points back along the reading direction.
  readonly property color foreground: Commons.Color.popups.text
  readonly property color accent: Commons.Color.accent
  readonly property color muted: Commons.Color.muted

  readonly property color hoverFill: Util.alpha(strip.accent, Style.hoverFillAlpha)
  readonly property color selectedFill: Util.alpha(strip.accent, Style.selectedFillAlpha)
  readonly property var days: Model.weekDays(strip.selectedDay !== "" ? strip.selectedDay : strip.todayDay)
  readonly property var selectedDate: Model.parseKey(strip.selectedDay !== "" ? strip.selectedDay : strip.todayDay)
  readonly property string selectedDateLabel: (strip.locale && strip.selectedDate)
    ? strip.selectedDate.toLocaleDateString(strip.locale, strip.strings.t("date.heading", "d MMMM yyyy"))
    : ""

  implicitWidth: Style.space(420)
  implicitHeight: contentColumn.implicitHeight

  Column {
    id: contentColumn
    width: strip.width
    spacing: Style.space(12)

    Item {
      id: header
      width: parent.width
      height: Math.max(titleBlock.implicitHeight, navRow.implicitHeight)

      Column {
        id: titleBlock
        anchors.left: parent.left
        anchors.right: navRow.left
        anchors.rightMargin: Style.space(12)
        anchors.top: parent.top
        spacing: Style.space(1)

        Row {
          width: parent.width
          spacing: Style.space(6)

          OpticalGlyph {
            width: Style.space(17)
            height: Style.space(17)
            paintedSize: Style.space(16)
            text: "󰄬"
            color: strip.accent
            fontFamily: Style.font.family
            anchors.verticalCenter: parent.verticalCenter
          }

          Text {
            width: parent.width - Style.space(23)
            textFormat: Text.PlainText
            text: strip.strings.t("panel.title", "Daily Tasks")
            elide: Text.ElideRight
            color: strip.foreground
            font.family: Style.font.family
            font.pixelSize: Style.font.heading
            font.bold: true
            anchors.verticalCenter: parent.verticalCenter
          }
        }

        Text {
          width: parent.width
          textFormat: Text.PlainText
          text: strip.selectedDateLabel
          elide: Text.ElideRight
          color: strip.muted
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
        }
      }

      Row {
        id: navRow
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: Style.space(2)

        PanelActionButton {
          objectName: "todoPreviousWeek"
          iconText: Commons.I18n.rightToLeft ? "󰅂" : "󰅁"
          tooltipText: strip.strings.t("calendar.previousWeek", "Previous week")
          foreground: strip.foreground
          fontFamily: Style.font.family
          onClicked: strip.weekRequested(-1)
        }

        PanelActionButton {
          objectName: "todoNextWeek"
          iconText: Commons.I18n.rightToLeft ? "󰅁" : "󰅂"
          tooltipText: strip.strings.t("calendar.nextWeek", "Next week")
          foreground: strip.foreground
          fontFamily: Style.font.family
          onClicked: strip.weekRequested(1)
        }

        PanelActionButton {
          objectName: "todoSearchOpen"
          iconText: "󰍉"
          tooltipText: strip.strings.t("search.open", "Search")
          foreground: strip.foreground
          fontFamily: Style.font.family
          onClicked: strip.searchRequested()
        }

        Button {
          objectName: "todoToday"
          text: strip.strings.t("calendar.today", "Today")
          foreground: strip.foreground
          accent: strip.accent
          fontFamily: Style.font.family
          fontSize: Style.font.bodySmall
          horizontalPadding: Style.space(8)
          verticalPadding: Style.space(2)
          bordered: true
          onClicked: strip.daySelected(strip.todayDay)
        }
      }
    }

    Row {
      id: weekRow
      width: parent.width
      spacing: Style.space(4)

      Repeater {
        model: strip.days

        delegate: Rectangle {
          id: tile
          required property string modelData
          required property int index

          readonly property bool selected: strip.selectedDay === tile.modelData
          readonly property bool isToday: strip.todayDay === tile.modelData
          readonly property bool hasOpen: strip.eventDays && strip.eventDays[tile.modelData] === true

          objectName: "todoDay-" + tile.modelData
          width: Math.max(0, (weekRow.width - weekRow.spacing * 6) / 7)
          height: Style.space(58)
          radius: Style.cornerRadius
          color: tile.selected
            ? strip.selectedFill
            : (tileHover.containsMouse ? strip.hoverFill : "transparent")
          border.width: Style.spacing.hairline
          border.color: tile.selected
            ? strip.accent
            : (tile.isToday
              ? Util.alpha(strip.accent, 0.6)
              : (tileHover.containsMouse
                ? Util.alpha(strip.accent, 0.35)
                : Style.normalBorderFor(strip.foreground, strip.accent)))

          Behavior on color {
            ColorAnimation { duration: Style.duration(120) }
          }

          Column {
            anchors.centerIn: parent
            spacing: Style.space(1)

            Text {
              anchors.horizontalCenter: parent.horizontalCenter
              textFormat: Text.PlainText
              text: String(strip.locale.dayName((tile.index + 1) % 7, Locale.ShortFormat)).toUpperCase()
              color: tile.selected ? strip.accent : strip.muted
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
              font.letterSpacing: 1
              font.bold: true
            }

            Text {
              anchors.horizontalCenter: parent.horizontalCenter
              textFormat: Text.PlainText
              text: Commons.I18n.formatNumber(Number(tile.modelData.slice(8, 10)))
              color: tile.selected || tile.isToday ? strip.accent : strip.foreground
              font.family: Style.font.family
              font.pixelSize: Style.font.body
              font.bold: tile.selected || tile.isToday
            }

            Item {
              anchors.horizontalCenter: parent.horizontalCenter
              width: Style.space(4)
              height: Style.space(4)

              Rectangle {
                anchors.centerIn: parent
                width: Style.space(4)
                height: width
                radius: width / 2
                visible: tile.hasOpen
                color: tile.selected ? strip.foreground : strip.accent
              }
            }
          }

          MouseArea {
            id: tileHover
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: strip.daySelected(tile.modelData)
          }
        }
      }
    }
  }
}
