import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.DCommon.Widgets
import qs.Modules.Plugins
import qs.Services

// bitcuboSystem — widget "updates" da casa (Dux Modular Shell).
// Motor = uupd (bootc stage + flatpak); aqui só a integração visual:
// verified_user quieto (em dia) ou refresh + "update" (staged); click abre o painel.
PluginComponent {
    id: root

    property bool staged: false
    property string version: "?"
    property string stagedVersion: ""
    property string busy: ""
    property string logText: ""

    function tail(text, n) {
        var s = String(text || "").trim();
        if (s.length > n)
            return "…" + s.slice(s.length - n);
        return s;
    }

    function refresh() {
        if (statusProc.running)
            return;
        statusProc.running = true;
    }

    function onVerify() {
        if (verifyProc.running || updateProc.running)
            return;
        busy = "Verificando…";
        logText = "";
        verifyProc.running = true;
    }

    function onUpdate() {
        if (verifyProc.running || updateProc.running)
            return;
        busy = "Atualizando (uupd)…";
        logText = "";
        updateProc.running = true;
    }

    function onReboot() {
        Quickshell.execDetached(["systemctl", "reboot"]);
    }

    Component.onCompleted: refresh()

    Timer {
        interval: 60000
        running: true
        repeat: true
        onTriggered: root.refresh()
    }

    Process {
        id: statusProc
        command: ["pkexec", "bootc", "status", "--json"]

        stdout: StdioCollector {
            onStreamFinished: {
                var raw = String(text || "");
                try {
                    var doc = JSON.parse(raw);
                    var st = (doc && doc.status) || {};
                    var booted = st.booted || {};
                    var image = booted.image || {};
                    root.version = image.version || image.digest || "?";
                    var stagedImage = (st.staged && st.staged.image) ? st.staged.image : null;
                    root.staged = stagedImage !== null;
                    root.stagedVersion = stagedImage ? (stagedImage.version || stagedImage.digest || "?") : "";
                } catch (e) {
                    console.warn("bitcuboSystem: bootc status invalido:", e);
                }
            }
        }
    }

    Process {
        id: verifyProc
        command: ["pkexec", "bootc", "upgrade", "--check"]

        stdout: StdioCollector {
            onStreamFinished: {
                if (String(text || "").trim().length > 0)
                    root.logText = root.tail(text, 600);
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                if (String(text || "").trim().length > 0)
                    root.logText = root.tail(text, 600);
            }
        }
        onExited: exitCode => {
            root.busy = "";
            if (exitCode !== 0 && !root.logText)
                root.logText = "bootc upgrade --check saiu com código " + exitCode;
            root.refresh();
        }
    }

    Process {
        id: updateProc
        command: ["pkexec", "uupd"]

        stdout: StdioCollector {
            onStreamFinished: {
                if (String(text || "").trim().length > 0)
                    root.logText = root.tail(text, 600);
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                if (String(text || "").trim().length > 0)
                    root.logText = root.tail(text, 600);
            }
        }
        onExited: exitCode => {
            root.busy = "";
            if (exitCode !== 0)
                root.logText = (root.logText ? root.logText + "\n" : "") + "uupd saiu com código " + exitCode;
            root.refresh();
        }
    }

    horizontalBarPill: Component {
        Row {
            spacing: 6

            DIcon {
                name: root.staged ? "refresh" : "verified_user"
                size: root.iconSize
                color: root.staged ? Theme.widgetActiveIconColor : Theme.widgetIconColor
                anchors.verticalCenter: parent.verticalCenter
            }

            StyledText {
                visible: root.staged
                text: "update"
                font.pixelSize: root.textSize
                color: Theme.widgetActiveTextColor
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }

    verticalBarPill: horizontalBarPill

    popoutWidth: 380
    popoutHeight: 430

    popoutContent: Component {
        PopoutComponent {
            id: popout
            headerText: "Atualizações"
            detailsText: "uupd cuida de bootc + flatpak · fwupd só notifica firmware"

            Component.onCompleted: root.refresh()

            Column {
                width: parent.width
                spacing: Theme.spacingM

                // Card do sistema no ar
                Rectangle {
                    width: parent.width
                    height: statusColumn.implicitHeight + Theme.spacingM * 2
                    radius: Theme.cornerRadius
                    color: Theme.surfaceContainerHigh

                    Column {
                        id: statusColumn
                        anchors.fill: parent
                        anchors.margins: Theme.spacingM
                        spacing: Theme.spacingXS

                        Row {
                            width: parent.width
                            spacing: Theme.spacingS

                            StyledText {
                                text: "Bit Cubo OS"
                                font.pixelSize: Theme.fontSizeMedium
                                font.weight: Theme.fontWeightBold
                                color: Theme.surfaceText
                            }

                            Rectangle {
                                radius: Theme.cornerRadius
                                color: Theme.withAlpha(Theme.primary, 0.15)
                                width: versionLabel.implicitWidth + Theme.spacingM
                                height: versionLabel.implicitHeight + 4

                                StyledText {
                                    id: versionLabel
                                    anchors.centerIn: parent
                                    text: root.version
                                    font.pixelSize: Theme.fontSizeSmall
                                    color: Theme.primary
                                }
                            }
                        }

                        Row {
                            spacing: Theme.spacingXS

                            DIcon {
                                name: root.staged ? "refresh" : "verified_user"
                                size: Theme.fontSizeMedium + 2
                                color: root.staged ? Theme.primary : Theme.surfaceVariantText
                            }

                            StyledText {
                                text: root.staged ? "Update pronto pra aplicar" : "Sistema em dia"
                                font.pixelSize: Theme.fontSizeSmall
                                color: root.staged ? Theme.primary : Theme.surfaceVariantText
                            }
                        }

                        StyledText {
                            width: parent.width
                            text: root.staged
                                ? "Nova imagem: " + root.stagedVersion + " · reinicie pra entrar nela"
                                : "O timer do uupd verifica em background (bootc + flatpak)."
                            font.pixelSize: Theme.fontSizeSmall
                            color: Theme.surfaceVariantText
                            wrapMode: Text.WordWrap
                        }
                    }
                }

                // Estado de trabalho
                Rectangle {
                    visible: root.busy.length > 0
                    width: parent.width
                    height: busyRow.implicitHeight + Theme.spacingM * 2
                    radius: Theme.cornerRadius
                    color: Theme.withAlpha(Theme.primary, 0.10)

                    Row {
                        id: busyRow
                        anchors.fill: parent
                        anchors.margins: Theme.spacingM
                        spacing: Theme.spacingXS

                        DIcon {
                            name: "progress_activity"
                            size: Theme.fontSizeMedium + 2
                            color: Theme.primary
                        }

                        StyledText {
                            text: root.busy
                            font.pixelSize: Theme.fontSizeSmall
                            color: Theme.primary
                        }
                    }
                }

                // Log do último comando
                Rectangle {
                    visible: root.logText.length > 0
                    width: parent.width
                    height: Math.min(logText.implicitHeight + Theme.spacingM * 2, 130)
                    radius: Theme.cornerRadius
                    color: Theme.withAlpha(Theme.surfaceText, 0.05)

                    StyledText {
                        id: logText
                        anchors.fill: parent
                        anchors.margins: Theme.spacingM
                        text: root.logText
                        font.pixelSize: Theme.fontSizeSmall
                        font.family: Theme.monoFontFamily
                        color: Theme.surfaceVariantText
                        wrapMode: Text.WrapAnywhere
                        elide: Text.ElideRight
                    }
                }

                DButton {
                    maximumWidth: parent.width
                    width: parent.width
                    text: "Atualizar agora"
                    iconName: "download"
                    enabled: root.busy.length === 0
                    onClicked: root.onUpdate()
                }

                Row {
                    width: parent.width
                    spacing: Theme.spacingS

                    DButton {
                        width: (parent.width - parent.spacing) / 2
                        text: "Verificar"
                        iconName: "search"
                        variant: "tonal"
                        enabled: root.busy.length === 0
                        onClicked: root.onVerify()
                    }

                    DButton {
                        width: (parent.width - parent.spacing) / 2
                        text: "Reiniciar"
                        iconName: "restart_alt"
                        variant: "tonal"
                        enabled: root.staged && root.busy.length === 0
                        onClicked: root.onReboot()
                    }
                }
            }
        }
    }
}
