import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// A compact month calendar. Emits picked("YYYY-MM-DD").
Column {
  id: root

  property string selected: ""
  property string today: ""
  property color foreground: Commons.Color.foreground
  property color accent: Commons.Color.accent
  property string fontFamily: Style.font.family
  property string prevTip: ""
  property string nextTip: ""

  property int year: new Date().getFullYear()
  property int month: new Date().getMonth()

  signal picked(string date)

  readonly property var locale: Qt.locale(Commons.I18n.formatLocale)
  // Qt.Monday = 1 ... Qt.Sunday = 7; Date.getDay() has Sunday = 0.
  readonly property int firstDay: locale.firstDayOfWeek % 7
  readonly property real cell: Math.floor(width / 7)

  function pad(n) { return (n < 10 ? "0" : "") + n }
  function iso(y, m, d) { return y + "-" + pad(m + 1) + "-" + pad(d) }

  function show(date) {
    var m = /^(\d{4})-(\d{2})-\d{2}$/.exec(String(date || "")) || /^(\d{4})-(\d{2})-\d{2}$/.exec(today)
    if (!m) return
    year = Number(m[1])
    month = Number(m[2]) - 1
  }

  function step(n) {
    var d = new Date(year, month + n, 1)
    year = d.getFullYear()
    month = d.getMonth()
  }

  readonly property var days: {
    var offset = (new Date(year, month, 1).getDay() - firstDay + 7) % 7
    var count = new Date(year, month + 1, 0).getDate()
    var weeks = Math.ceil((offset + count) / 7)
    var out = []
    for (var i = 0; i < weeks * 7; i++) {
      var d = i - offset + 1
      out.push(d >= 1 && d <= count ? d : 0)
    }
    return out
  }

  spacing: Style.space(6)

  RowLayout {
    width: parent.width

    PanelActionButton {
      iconText: Commons.I18n.rightToLeft ? "󰅂" : "󰅁"
      tooltipText: root.prevTip
      foreground: root.foreground
      fontFamily: root.fontFamily
      onClicked: root.step(-1)
    }
    Text {
      Layout.fillWidth: true
      horizontalAlignment: Text.AlignHCenter
      text: new Date(root.year, root.month, 1).toLocaleDateString(root.locale, "MMMM yyyy")
      textFormat: Text.PlainText
      color: root.foreground
      font.family: root.fontFamily
      font.pixelSize: Style.font.body
      font.bold: true
    }
    PanelActionButton {
      iconText: Commons.I18n.rightToLeft ? "󰅁" : "󰅂"
      tooltipText: root.nextTip
      foreground: root.foreground
      fontFamily: root.fontFamily
      onClicked: root.step(1)
    }
  }

  Grid {
    columns: 7

    Repeater {
      model: 7
      Text {
        required property int index
        width: root.cell
        horizontalAlignment: Text.AlignHCenter
        text: root.locale.dayName((root.firstDay + index) % 7, Locale.ShortFormat).substring(0, 2)
        textFormat: Text.PlainText
        color: Qt.darker(root.foreground, 1.55)
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
      }
    }

    Repeater {
      model: root.days
      Item {
        id: dayCell
        required property int modelData
        readonly property string date: modelData > 0 ? root.iso(root.year, root.month, modelData) : ""
        readonly property bool isSelected: date !== "" && date === root.selected
        readonly property bool isToday: date !== "" && date === root.today
        width: root.cell
        height: Style.space(26)

        Rectangle {
          anchors.centerIn: parent
          width: Math.min(parent.width, parent.height) - Style.space(2)
          height: width
          radius: width / 2
          visible: dayCell.modelData > 0 && (dayCell.isSelected || dayMouse.containsMouse || dayCell.isToday)
          color: dayCell.isSelected ? root.accent : (dayMouse.containsMouse ? Style.hoverFillFor(root.foreground, root.accent) : "transparent")
          border.width: dayCell.isToday && !dayCell.isSelected ? 1 : 0
          border.color: root.accent
        }

        Text {
          anchors.centerIn: parent
          visible: dayCell.modelData > 0
          text: Commons.I18n.formatNumber(dayCell.modelData)
          textFormat: Text.PlainText
          color: dayCell.isSelected ? Commons.Color.background
            : (dayCell.date !== "" && root.today !== "" && dayCell.date < root.today ? Qt.darker(root.foreground, 1.55) : root.foreground)
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall
        }

        MouseArea {
          id: dayMouse
          anchors.fill: parent
          enabled: dayCell.modelData > 0
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: root.picked(dayCell.date)
        }
      }
    }
  }
}
