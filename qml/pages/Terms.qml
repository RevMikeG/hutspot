import QtQuick 2.0
import Sailfish.Silica 1.0

Page {
    id: page
    allowedOrientations: Orientation.All
    property bool mandatory: false
    property bool privacyOnly: false
    property bool inMainApp: false

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge
        PullDownMenu {
            visible: page.inMainApp
            MenuItem {
                text: qsTr("Main menu")
                onClicked: app.openMainMenu()
            }
        }
        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingMedium
            PageHeader { title: page.privacyOnly ? qsTr("Privacy information") : qsTr("Terms of use") }
            Label {
                visible: page.mandatory
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.WordWrap
                color: Theme.secondaryColor
                text: qsTr("Before continuing, read the terms of use and privacy information. Declining closes Hutspot Solo without starting playback or changing your existing settings.")
            }
            Button {
                visible: !page.privacyOnly
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Privacy information")
                onClicked: pageStack.push(Qt.resolvedUrl("Terms.qml"), {privacyOnly: true, inMainApp: page.inMainApp})
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                textFormat: Text.PlainText
                font.pixelSize: Theme.fontSizeSmall
                text: page.privacyOnly ? userTerms.privacyText : userTerms.termsText
            }
            Label {
                visible: userTerms.errorMessage.length > 0
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.WordWrap
                color: Theme.highlightColor
                text: userTerms.errorMessage
            }
            TextSwitch {
                id: consent
                visible: page.mandatory
                enabled: userTerms.available
                text: qsTr("I agree to the terms of use")
                description: qsTr("I have had the opportunity to read the privacy information.")
                checked: false
            }
            Button {
                visible: page.mandatory
                anchors.horizontalCenter: parent.horizontalCenter
                enabled: consent.checked && userTerms.available && !userTerms.accepted
                text: qsTr("Accept and continue")
                onClicked: userTerms.accept()
            }
            Button {
                visible: page.mandatory
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Decline and close")
                onClicked: userTerms.decline()
            }
            Label {
                visible: !page.mandatory && !page.privacyOnly && userTerms.accepted
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.WordWrap
                color: Theme.secondaryColor
                text: qsTr("These terms have been accepted on this device.")
            }
        }
        VerticalScrollDecorator { }
    }
    onStatusChanged: {
        if (!page.inMainApp) return
        if (status === PageStatus.Activating) app.dockedPanel.setHidden()
        else if (status === PageStatus.Deactivating) app.dockedPanel.resetHidden()
    }
}
