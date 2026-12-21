/** Spotify Soloist user-level setup and maintenance. License: MIT */
import QtQuick 2.0
import Sailfish.Silica 1.0

Page {
    id: page
    allowedOrientations: Orientation.All
    property var engine: app.soloist
    property bool savingKey: false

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
                    !engine.installationComplete ? qsTr("Not installed") :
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
                enabled: engine.serviceAvailable && !engine.busy && !engine.maintenanceBusy &&
                    (engine.serviceRunning || (engine.installationComplete && engine.apiKeyConfigured))
                text: engine.serviceRunning ? qsTr("Stop Soloist") : qsTr("Start Soloist")
                onClicked: if (engine.serviceRunning) engine.stop(); else engine.start()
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
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                enabled: engine.maintenanceAllowed && secret.text.trim().length > 0
                text: qsTr("Save API key")
                onClicked: {
                    page.savingKey = true
                    engine.runMaintenance("key", secret.text.trim(), false)
                    secret.text = ""
                }
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.WordWrap
                visible: page.savingKey && engine.maintenanceMessage.length > 0
                text: engine.maintenanceMessage
            }

            SectionHeader { text: qsTr("Installation and updates") }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.WordWrap
                color: Theme.secondaryColor
                text: qsTr("Soloist builds are valid for 90 days. Hutspot Solo checks the installed build daily while open. Updates come directly from Spotify. Stop Soloist before installing, updating or changing its key; this prevents playback being interrupted by maintenance.")
            }
            TextSwitch {
                id: localControl
                visible: !engine.installationComplete
                checked: engine.localControlConfigured
                text: qsTr("Enable local playback controls")
                enabled: engine.maintenanceAllowed
                description: qsTr("Required for local podcast and audiobook control. Other processes on your phone could also access the unauthenticated loopback-only interface.")
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.WordWrap
                color: Theme.secondaryColor
                visible: !engine.apiKeyConfigured
                text: qsTr("Save your personal Soloist API key above before downloading the receiver.")
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                enabled: engine.maintenanceAllowed && engine.apiKeyConfigured
                text: engine.installationComplete ? qsTr("Download and update") : qsTr("Download and install")
                onClicked: {
                    page.savingKey = false
                    engine.runMaintenance(engine.installationComplete ? "update" : "install", "", localControl.checked)
                }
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
                onClicked: {
                    page.savingKey = false
                    engine.runMaintenance("rollback", "", false)
                }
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
                visible: !page.savingKey && engine.maintenanceMessage.length > 0
                text: engine.maintenanceMessage
            }

            SectionHeader { text: qsTr("Local playback controls") }
            DetailItem {
                label: qsTr("Managed local controls")
                value: engine.localControlConfigured ? qsTr("Enabled") : qsTr("Disabled")
                visible: engine.installationComplete
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                color: Theme.secondaryColor
                wrapMode: Text.WordWrap
                visible: engine.installationComplete
                text: qsTr("Stop Soloist before changing this preference. Enabling local controls allows direct playback and device activation, but other processes on this phone could also access the unauthenticated loopback-only interface.")
            }
            Button {
                visible: engine.installationComplete
                anchors.horizontalCenter: parent.horizontalCenter
                enabled: engine.maintenanceAllowed && engine.apiKeyConfigured
                text: engine.localControlConfigured ? qsTr("Disable local controls") : qsTr("Enable local controls")
                onClicked: {
                    page.savingKey = false
                    engine.runMaintenance("control", "", !engine.localControlConfigured)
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
