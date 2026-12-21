/** Spotify Soloist user-level setup and maintenance. License: MIT */
import QtQuick 2.0
import Sailfish.Silica 1.0

Page {
    id: page
    allowedOrientations: Orientation.All
    property var engine: app.soloist

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: content.height + Theme.paddingLarge
        PullDownMenu {
            MenuItem {
                text: qsTr("Main menu")
                onClicked: app.openMainMenu()
            }
            MenuItem {
                text: qsTr("Check installed build")
                enabled: !engine.maintenanceBusy
                onClicked: engine.checkBuild()
            }
        }
        Column {
            id: content
            width: parent.width
            spacing: Theme.paddingMedium

            PageHeader { title: qsTr("Soloist maintenance") }

            DetailItem {
                label: qsTr("Service")
                value: engine.serviceRunning ? qsTr("Running") :
                    engine.activeState === "failed" ? qsTr("Failed") : qsTr("Stopped")
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.Wrap
                text: engine.maintenanceChecking ? qsTr("Checking installed build…") :
                    (engine.buildVersion || qsTr("Build not checked. Pull down to check."))
            }
            DetailItem {
                label: qsTr("Build lifetime")
                value: engine.daysRemaining === -999 ? qsTr("Unknown") :
                    engine.daysRemaining <= 0 ? qsTr("Expired") : qsTr("%1 days remaining").arg(engine.daysRemaining)
            }
            DetailItem {
                label: qsTr("Personal API key")
                value: engine.apiKeyConfigured ? qsTr("Configured") : qsTr("Not configured")
            }

            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                enabled: engine.serviceAvailable && !engine.busy && !engine.maintenanceBusy
                text: engine.serviceRunning ? qsTr("Stop Soloist") : qsTr("Start Soloist")
                onClicked: if (engine.serviceRunning) engine.stop(); else engine.start()
            }

            SectionHeader { text: qsTr("Installation and updates") }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.WordWrap
                color: Theme.secondaryColor
                text: qsTr("Soloist builds are valid for 90 days. Hutspot Solo checks the installed build daily while open. Updates come directly from Spotify. Stop Soloist before installing, updating or changing its key; this prevents playback being interrupted by maintenance.")
            }
            Button {
                visible: engine.unitConfigured || engine.serviceAvailable
                anchors.horizontalCenter: parent.horizontalCenter
                enabled: engine.maintenanceAllowed && engine.apiKeyConfigured && engine.unitConfigured
                text: qsTr("Download and update")
                onClicked: engine.runMaintenance("update", "", false)
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.WordWrap
                color: Theme.highlightColor
                visible: !engine.helperAvailable
                text: qsTr("Maintenance helper not found in this package. Reinstall the latest Hutspot Solo RPM. Your existing receiver and credentials are unchanged.")
            }
            Button {
                visible: engine.backupAvailable
                anchors.horizontalCenter: parent.horizontalCenter
                enabled: engine.maintenanceAllowed
                text: qsTr("Restore previous build")
                onClicked: engine.runMaintenance("rollback", "", false)
            }
            BusyIndicator {
                anchors.horizontalCenter: parent.horizontalCenter
                running: engine.maintenanceBusy
                size: BusyIndicatorSize.Medium
                visible: running
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.WordWrap
                visible: engine.maintenanceMessage.length > 0
                text: engine.maintenanceMessage
            }

            SectionHeader { text: qsTr("Local playback controls") }
            DetailItem {
                label: qsTr("Managed local controls")
                value: engine.localControlConfigured ? qsTr("Enabled") : qsTr("Disabled")
                visible: engine.unitConfigured
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                color: Theme.secondaryColor
                wrapMode: Text.WordWrap
                visible: engine.unitConfigured
                text: qsTr("Stop Soloist before changing this preference. Enabling local controls allows direct playback and device activation, but other processes on this phone could also access the unauthenticated loopback-only interface.")
            }
            Button {
                visible: engine.unitConfigured
                anchors.horizontalCenter: parent.horizontalCenter
                enabled: engine.maintenanceAllowed && engine.apiKeyConfigured
                text: engine.localControlConfigured ? qsTr("Disable local controls") : qsTr("Enable local controls")
                onClicked: engine.runMaintenance("control", "", !engine.localControlConfigured)
            }

            SectionHeader { text: qsTr("Personal API key") }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Open Spotify developer dashboard")
                onClicked: Qt.openUrlExternally("https://developer.spotify.com/dashboard")
            }
            TextField {
                id: secret
                width: parent.width
                label: qsTr("Personal Soloist API key")
                placeholderText: engine.apiKeyConfigured ? qsTr("Configured — enter only to replace") : qsTr("Enter personal key")
                echoMode: TextInput.Password
                inputMethodHints: Qt.ImhHiddenText | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                enabled: engine.maintenanceAllowed
            }
            TextSwitch {
                id: localControl
                visible: !engine.unitConfigured
                checked: false
                text: qsTr("Enable local playback controls")
                description: qsTr("Required for local podcast and audiobook control. Other processes on your phone could also access the unauthenticated loopback-only interface.")
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                enabled: engine.maintenanceAllowed && (secret.text.trim().length > 0 ||
                         (!engine.serviceAvailable && !engine.unitConfigured && engine.apiKeyConfigured))
                text: engine.unitConfigured || engine.serviceAvailable ? qsTr("Save new API key") : qsTr("Download and install")
                onClicked: {
                    engine.runMaintenance((engine.unitConfigured || engine.serviceAvailable) ? "key" : "install", secret.text.trim(), localControl.checked)
                    secret.text = ""
                }
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                color: Theme.secondaryColor
                wrapMode: Text.WordWrap
                text: qsTr("For first-time pairing, start Soloist, open an official Spotify app on another device on the same network, select Jolla (Soloist) and start a track. Use the same Spotify account in both apps. Existing pairing data is kept during updates.")
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Official setup guide")
                onClicked: Qt.openUrlExternally("https://developer.spotify.com/personal/documentation/soloist/tutorials/getting-started")
            }
        }
        VerticalScrollDecorator {}
    }

    onStatusChanged: if (status === PageStatus.Activating) {
        engine.refresh()
        engine.checkBuild()
    }
}
