import QtQuick
import org.kde.kirigami as Kirigami
import "layouts.js" as Cfg

// The row of mini layouts shown at the top of the screen.
Rectangle {
    id: strip

    property int hoverLayout: -1
    property int hoverZone: -1
    property bool interactive: false
    property var layouts: Cfg.layouts
    property int tileW: 120     // size of each mini layout (set from the settings)
    property int tileH: 76
    signal picked(int layout, int zone)

    readonly property color hl: Kirigami.Theme.highlightColor
    readonly property color fg: Kirigami.Theme.textColor
    readonly property color bg: Kirigami.Theme.backgroundColor

    width: row.implicitWidth + 24
    height: row.implicitHeight + 24
    radius: 14
    color: Qt.rgba(bg.r, bg.g, bg.b, 0.96)
    border.width: 1
    border.color: Qt.rgba(fg.r, fg.g, fg.b, 0.15)

    // stop clicks between tiles from reaching the "dismiss" area behind
    MouseArea { anchors.fill: parent; enabled: strip.interactive }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 14

        Repeater {
            id: layoutRep
            model: strip.layouts.length

            delegate: Item {
                id: tile
                property int li: index
                width: strip.tileW
                height: strip.tileH

                // accent frame marks your KDE (Meta+T) layout
                Rectangle {
                    visible: !!(strip.layouts[tile.li] && strip.layouts[tile.li].kde)
                    anchors.fill: parent
                    anchors.margins: -4
                    radius: 7
                    color: "transparent"
                    border.width: 1
                    border.color: strip.hl
                }

                Repeater {
                    model: strip.layouts[tile.li] ? strip.layouts[tile.li].zones : []
                    delegate: Rectangle {
                        property int zi: index
                        readonly property bool hot: strip.hoverLayout === tile.li && strip.hoverZone === zi
                        x: modelData[0] * tile.width + 2.5
                        y: modelData[1] * tile.height + 2.5
                        width: modelData[2] * tile.width - 5
                        height: modelData[3] * tile.height - 5
                        radius: 4
                        color: hot ? strip.hl : Qt.rgba(strip.fg.r, strip.fg.g, strip.fg.b, 0.24)
                        border.width: 1
                        border.color: hot ? strip.hl : Qt.rgba(strip.fg.r, strip.fg.g, strip.fg.b, 0.50)
                        Behavior on color { ColorAnimation { duration: 90 } }

                        MouseArea {
                            anchors.fill: parent
                            enabled: strip.interactive
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: { strip.hoverLayout = tile.li; strip.hoverZone = parent.zi; }
                            onExited: if (strip.hoverLayout === tile.li && strip.hoverZone === parent.zi) {
                                strip.hoverLayout = -1; strip.hoverZone = -1;
                            }
                            onClicked: strip.picked(tile.li, parent.zi)
                        }
                    }
                }
            }
        }
    }

    // Which zone is under (px, py)? Coordinates are in strip.parent's space.
    function hitTest(px, py) {
        for (var li = 0; li < layoutRep.count; li++) {
            var tile = layoutRep.itemAt(li);
            if (!tile) continue;
            for (var i = 0; i < tile.children.length; i++) {
                var ch = tile.children[i];
                if (ch.zi === undefined) continue;
                var p = ch.mapFromItem(strip.parent, px, py);
                if (ch.contains(Qt.point(p.x, p.y)))
                    return { layout: li, zone: ch.zi };
            }
        }
        return null;
    }
}
