import QtQuick 2.2
import Sailfish.Silica 1.0

Page {
    id: root

    readonly property bool hasPlayerDock: app.navigation_menu_type.value === 3
    readonly property real dockSpace: hasPlayerDock ? playerDock.height : app.dockedPanel.visibleSize
    readonly property bool dockExpanded: hasPlayerDock || app.dockedPanel.expanded

    // In player-control mode the controls belong to the page. The list's
    // viewport reserves their space; scrolling never opens an overlapping
    // window-level DockedPanel or moves a control under a finger.
    propagateComposedEvents: !hasPlayerDock

    ControlPanel {
        id: playerDock
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        z: 100
        visible: root.hasPlayerDock
        enabled: visible && root.status === PageStatus.Active
        height: root.hasPlayerDock ? implicitHeight : 0
    }
}
