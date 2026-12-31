import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../bitcubo-ui"

// Menu de energia/sessão do Bit Cubo Shell: bloquear, suspender, sair,
// reiniciar e desligar. Overlay de vidro central, sem scrim (como Settings),
// com confirmação inline para ações destrutivas.
PanelWindow {
    id: menu

    property bool opened: false
    property bool contentShown: false
    property string confirmAction: ""

    readonly property string shellCli: Quickshell.env("BITCUBO_SHELL_CLI") || "bitcubo-shell"

    readonly property var quickActions: [
        { "id": "lock", "icon": "lock", "label": I18n.tr("session.lock"), "desc": I18n.tr("session.lockDesc"), "confirm": false, "danger": false },
        { "id": "suspend", "icon": "sleep", "label": I18n.tr("session.suspend"), "desc": I18n.tr("session.suspendDesc"), "confirm": false, "danger": false },
        { "id": "logout", "icon": "logout", "label": I18n.tr("session.logout"), "desc": I18n.tr("session.logoutDesc"), "confirm": true, "danger": false },
        { "id": "reboot", "icon": "restart", "label": I18n.tr("session.reboot"), "desc": I18n.tr("session.rebootDesc"), "confirm": true, "danger": false }
    ]

    WlrLayershell.namespace: "bitcubo-shell-session"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: menu.opened ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    anchors { top: true; left: true; right: true; bottom: true }
    margins { top: 0; left: 0; right: 0; bottom: 0 }
    color: "transparent"
    visible: menu.opened
    focusable: true
    exclusionMode: ExclusionMode.Ignore

    BackgroundEffect.blurRegion: Region {
        item: panel
        radius: Theme.radiusXl
    }

    function actionFor(id) {
        if (id === "poweroff") {
            return {
                "id": "poweroff",
                "icon": "power",
                "label": I18n.tr("session.poweroff"),
                "desc": I18n.tr("session.poweroffDesc"),
                "confirm": true,
                "danger": true
            };
        }
        for (var i = 0; i < menu.quickActions.length; i++) {
            if (menu.quickActions[i].id === id)
                return menu.quickActions[i];
        }
        return null;
    }

    function confirmMessage() {
        if (menu.confirmAction === "logout")
            return I18n.tr("session.confirmLogout");
        if (menu.confirmAction === "reboot")
            return I18n.tr("session.confirmReboot");
        if (menu.confirmAction === "poweroff")
            return I18n.tr("session.confirmPoweroff");
        return "";
    }

    function open() {
        hideTimer.stop();
        menu.opened = true;
        menu.contentShown = false;
        menu.confirmAction = "";
        Qt.callLater(function() {
            if (menu.opened) {
                menu.contentShown = true;
                focusTimer.restart();
            }
        });
    }

    function close() {
        if (!menu.opened)
            return;
        menu.confirmAction = "";
        menu.contentShown = false;
        hideTimer.restart();
    }

    function toggle() {
        if (menu.opened && menu.contentShown)
            menu.close();
        else
            menu.open();
    }

    function trigger(action) {
        if (!action)
            return;
        if (action.confirm === true) {
            menu.confirmAction = action.id;
            focusCatcher.forceActiveFocus();
            return;
        }
        execute(action.id);
    }

    function execute(id) {
        menu.confirmAction = "";
        menu.close();
        Quickshell.execDetached([menu.shellCli, "session", String(id)]);
    }

    function confirm() {
        var id = menu.confirmAction;
        if (id.length === 0)
            return;
        execute(id);
    }

    function cancelConfirm() {
        menu.confirmAction = "";
        focusCatcher.forceActiveFocus();
    }

    Timer {
        id: hideTimer
        interval: Math.max(60, Theme.effectiveDurFast)
        repeat: false
        onTriggered: {
            if (!menu.contentShown)
                menu.opened = false;
        }
    }

    Timer {
        id: focusTimer
        interval: 30
        repeat: false
        onTriggered: {
            if (menu.opened)
                focusCatcher.forceActiveFocus();
        }
    }

    Item {
        id: focusCatcher
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: {
            if (menu.confirmAction.length > 0)
                menu.cancelConfirm();
            else
                menu.close();
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: menu.close()
    }

    Item {
        id: panel
        anchors.centerIn: parent
        width: Math.min(400, menu.width - 24)
        height: cardCol.implicitHeight + 28
        opacity: menu.contentShown ? 1 : 0
        scale: menu.contentShown ? 1 : 0.97

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.effectiveDurBase
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.curveDecelerate
            }
        }
        Behavior on scale {
            NumberAnimation {
                duration: Theme.effectiveDurBase
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.curveDecelerate
            }
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
        }

        GlassSurface {
            anchors.fill: parent
            glassRadius: Theme.radiusXl
            tint: Theme.glassPopup
        }

        Column {
            id: cardCol
            x: 14
            y: 14
            width: parent.width - 28
            spacing: 12
            z: 1

            RowLayout {
                width: parent.width
                spacing: 8

                BitIcon {
                    name: "power"
                    size: 18
                    color: Theme.accent
                }

                Text {
                    Layout.fillWidth: true
                    text: I18n.tr("session.title")
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.bodyStrongSize
                    font.weight: Theme.bodyStrongWeight
                    elide: Text.ElideRight
                }

                IconButton {
                    icon: "close"
                    iconSize: 15
                    buttonSize: 28
                    accessibleName: I18n.tr("bar.close")
                    onClicked: menu.close()
                }
            }

            Rectangle {
                width: parent.width
                height: 1
                color: Theme.separator
                opacity: 0.8
            }

            // Ações rápidas (2x2) ou confirmação inline
            Column {
                visible: menu.confirmAction.length === 0
                width: parent.width
                spacing: 8

                GridLayout {
                    width: parent.width
                    columns: 2
                    columnSpacing: 8
                    rowSpacing: 8

                    Repeater {
                        model: menu.quickActions

                        delegate: Rectangle {
                            id: quickCard
                            readonly property var action: modelData
                            Layout.fillWidth: true
                            Layout.preferredHeight: 72
                            radius: Theme.radiusMd
                            color: cardMouse.containsMouse
                                ? Theme.withAlpha(Theme.bgHigh, 0.78)
                                : Theme.withAlpha(Theme.bgHigh, 0.45)
                            border.width: 1
                            border.color: Theme.withAlpha(Theme.outline, 0.55)
                            scale: cardMouse.pressed ? 0.98 : 1.0

                            Behavior on color {
                                ColorAnimation { duration: Theme.effectiveDurFast }
                            }
                            Behavior on scale {
                                NumberAnimation { duration: Theme.effectiveDurFast }
                            }

                            Column {
                                anchors.fill: parent
                                anchors.margins: 10
                                spacing: 4

                                Row {
                                    spacing: 8

                                    BitIcon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        name: quickCard.action.icon
                                        size: 18
                                        color: Theme.accent
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: quickCard.action.label
                                        color: Theme.textPrimary
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.compactStrongSize
                                        font.weight: Theme.compactStrongWeight
                                    }
                                }

                                Text {
                                    width: parent.width
                                    text: quickCard.action.desc
                                    color: Theme.textSecondary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.captionSize
                                    font.weight: Theme.captionWeight
                                    wrapMode: Text.WordWrap
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                }
                            }

                            MouseArea {
                                id: cardMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: menu.trigger(quickCard.action)
                            }
                        }
                    }
                }

                // Desligar (linha inteira, destrutivo)
                Rectangle {
                    id: powerOffRow
                    width: parent.width
                    height: 44
                    radius: Theme.radiusMd
                    color: powerMouse.containsMouse
                        ? Theme.withAlpha(Theme.error, 0.16)
                        : Theme.withAlpha(Theme.error, 0.08)
                    border.width: 1
                    border.color: Theme.withAlpha(Theme.error, 0.35)
                    scale: powerMouse.pressed ? 0.985 : 1.0

                    Behavior on color {
                        ColorAnimation { duration: Theme.effectiveDurFast }
                    }
                    Behavior on scale {
                        NumberAnimation { duration: Theme.effectiveDurFast }
                    }

                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: 12
                        spacing: 10

                        BitIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: "power"
                            size: 18
                            color: Theme.error
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: I18n.tr("session.poweroff")
                            color: Theme.error
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.compactStrongSize
                            font.weight: Theme.compactStrongWeight
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "· " + I18n.tr("session.poweroffDesc")
                            color: Theme.withAlpha(Theme.error, 0.78)
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.captionSize
                            font.weight: Theme.captionWeight
                            elide: Text.ElideRight
                        }
                    }

                    MouseArea {
                        id: powerMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: menu.trigger(menu.actionFor("poweroff"))
                    }
                }
            }

            // Confirmação inline
            Column {
                visible: menu.confirmAction.length > 0
                width: parent.width
                spacing: 10

                Rectangle {
                    width: parent.width
                    height: confirmRow.implicitHeight + 20
                    radius: Theme.radiusMd
                    color: menu.confirmAction === "poweroff"
                        ? Theme.withAlpha(Theme.error, 0.10)
                        : Theme.withAlpha(Theme.bgHigh, 0.45)
                    border.width: 1
                    border.color: menu.confirmAction === "poweroff"
                        ? Theme.withAlpha(Theme.error, 0.35)
                        : Theme.withAlpha(Theme.outline, 0.55)

                    RowLayout {
                        id: confirmRow
                        x: 10
                        y: 10
                        width: parent.width - 20
                        spacing: 10

                        Rectangle {
                            Layout.preferredWidth: 32
                            Layout.preferredHeight: 32
                            radius: Theme.radiusSm
                            color: Theme.withAlpha(
                                menu.confirmAction === "poweroff" ? Theme.error : Theme.accent, 0.14)

                            BitIcon {
                                anchors.centerIn: parent
                                name: {
                                    var a = menu.actionFor(menu.confirmAction);
                                    return a ? a.icon : "power";
                                }
                                size: 18
                                color: menu.confirmAction === "poweroff" ? Theme.error : Theme.accent
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: menu.confirmMessage()
                            color: Theme.textPrimary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.compactStrongSize
                            font.weight: Theme.compactStrongWeight
                            wrapMode: Text.WordWrap
                        }
                    }
                }

                RowLayout {
                    width: parent.width
                    spacing: 8

                    Item { Layout.fillWidth: true }

                    BitButton {
                        kind: "outline"
                        label: I18n.tr("controlCenter.cancel")
                        buttonHeight: 32
                        onClicked: menu.cancelConfirm()
                    }

                    BitButton {
                        kind: menu.confirmAction === "poweroff" ? "destructive" : "primary"
                        icon: {
                            var a = menu.actionFor(menu.confirmAction);
                            return a ? a.icon : "power";
                        }
                        label: I18n.tr("session.confirm")
                        buttonHeight: 32
                        onClicked: menu.confirm()
                    }
                }
            }

            // Aviso de atualização pronta (imagem staged / recém-aplicada)
            Rectangle {
                visible: (Updates.staged || Updates.updateSucceeded) && !Updates.applying
                    && menu.confirmAction.length === 0
                width: parent.width
                height: stagedRow.implicitHeight + 16
                radius: Theme.radiusMd
                color: Theme.withAlpha(Theme.gold, 0.10)
                border.width: 1
                border.color: Theme.withAlpha(Theme.gold, 0.32)

                RowLayout {
                    id: stagedRow
                    x: 10
                    y: 10
                    width: parent.width - 20
                    spacing: 8

                    BitIcon {
                        name: "restart"
                        size: 16
                        color: Theme.gold
                    }

                    Text {
                        Layout.fillWidth: true
                        text: I18n.tr("updates.updateReady")
                        color: Theme.gold
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.captionSize
                        font.weight: Theme.captionStrongWeight
                        wrapMode: Text.WordWrap
                    }
                }
            }

            // Contagem regressiva pós-atualização em andamento
            RowLayout {
                visible: Updates.postActionSeconds > 0
                width: parent.width
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    text: Updates.postUpdateAction === "poweroff"
                        ? I18n.tr("updates.postPoweroff", Updates.postActionSeconds)
                        : I18n.tr("updates.postReboot", Updates.postActionSeconds)
                    color: Theme.gold
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.captionStrongSize
                    font.weight: Theme.captionStrongWeight
                }

                BitButton {
                    kind: "outline"
                    label: I18n.tr("controlCenter.cancel")
                    buttonHeight: 28
                    onClicked: Updates.cancelPostAction()
                }
            }
        }
    }
}
