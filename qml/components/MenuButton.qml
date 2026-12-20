import QtQuick 2.2
import Sailfish.Silica 1.0

IconButton {
    id: menuIcon
    property bool allowPlayerMenu: false
    z: 10

    anchors.verticalCenter: parent._titleItem.verticalCenter
    anchors.right: parent._titleItem.left
    icon.height: Theme.iconSizeSmall
    icon.fillMode: Image.PreserveAspectFit
    icon.source: app.navigation_menu_type.value === 1
                 ? "image://hutspot-icons/icon-m-toolbar"
                 : "image://theme/icon-m-menu"

    // show button only when not having a panel or menu is not an attached page
    enabled: app.navigation_menu_type.value <= 1 ||
             (allowPlayerMenu && app.navigation_menu_type.value === 3)

    visible: enabled

    onClicked: {
        if(app.navigation_menu_type.value === 1) {
            app.dockedPanel.open = true
        } else {
            app.openMainMenu()
        }
    }
}

