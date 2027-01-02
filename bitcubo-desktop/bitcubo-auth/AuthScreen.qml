import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import "../bitcubo-ui"

// Tela de autenticação compartilhada entre o Bit Cubo Lock e o Bit Cubo Greeter.
// O mesmo componente/visual é usado nos dois modos ("lock" | "greeter"); os
// entrypoints só trocam o backend (PAM/session-lock vs greetd) e os textos.
Item {
    id: root

    property string mode: "lock" // "lock" | "greeter"
    property string wallpaperPath: ""
    property string userName: "user"
    property string displayName: ""
    property string cornerLabel: ""
    property string cornerIcon: "keyboard"
    property string errorText: ""
    property string statusText: ""
    property bool busy: false
    property bool capsLockOn: false
    property bool inputEnabled: true
    property int failedAttempts: 0
    property int resetNonce: 0
    // Somente no greeter: lista de usuários/sessões para troca sem sair da tela.
    property var userOptions: []
    property var sessionOptions: []
    property int sessionIndex: 0

    signal submitted(string password)
    signal userSelected(string username)
    signal sessionSelected(int index)

    readonly property bool isGreeter: root.mode === "greeter"
    readonly property bool canChooseUser: root.isGreeter && root.userOptions.length > 1
    readonly property bool canChooseSession: root.isGreeter && root.sessionOptions.length > 1
    property bool userMenuOpen: false
    property bool sessionMenuOpen: false
    function closeMenus() {
        root.userMenuOpen = false;
        root.sessionMenuOpen = false;
    }
    readonly property string shownName: root.displayName.length > 0 ? root.displayName : root.userName
    readonly property string initial: {
        var n = root.shownName.length > 0 ? root.shownName : root.userName;
        return n.length > 0 ? n.charAt(0).toUpperCase() : "?";
    }
    readonly property real unit: Math.max(1, Math.min(root.width, root.height))
    readonly property int clockSize: Math.max(64, Math.round(root.unit * 0.12))
    readonly property string hours: String(root.now.getHours()).padStart(2, "0")
    readonly property string minutes: String(root.now.getMinutes()).padStart(2, "0")

    property date now: new Date()

    function wallpaperUrl(path) {
        var p = String(path || "").trim();
        if (p.length === 0)
            return "";
        if (p.indexOf("file://") === 0)
            return p;
        if (p.charAt(0) !== "/")
            p = "/" + p;
        var parts = p.split("/");
        for (var i = 0; i < parts.length; i++)
            parts[i] = encodeURIComponent(parts[i]);
        return "file://" + parts.join("/");
    }

    function focusInput() {
        if (!root.inputEnabled || root.busy)
            return;
        passwordInput.forceActiveFocus();
    }

    function submit() {
        if (root.busy || !root.inputEnabled)
            return;
        var pw = String(passwordInput.text || "");
        if (pw.length === 0) {
            passwordInput.forceActiveFocus();
            return;
        }
        passwordInput.text = "";
        root.submitted(pw);
    }

    Component.onCompleted: Qt.callLater(root.focusInput)

    Connections {
        target: root
        function onResetNonceChanged() {
            passwordInput.text = "";
            root.closeMenus();
            Qt.callLater(root.focusInput);
        }
        function onBusyChanged() {
            if (root.busy)
                root.closeMenus();
            else
                Qt.callLater(root.focusInput);
        }
        function onUserNameChanged() {
            root.closeMenus();
        }
        function onInputEnabledChanged() {
            if (root.inputEnabled)
                Qt.callLater(root.focusInput);
        }
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: root.now = new Date()
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.dark ? Theme.bgBase : "#ffffff"
    }

    Image {
        id: wallpaper
        anchors.fill: parent
        source: root.wallpaperUrl(root.wallpaperPath)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        smooth: true
        visible: status === Image.Ready
        layer.enabled: status === Image.Ready
        layer.effect: MultiEffect {
            blurEnabled: true
            blur: 0.55
            blurMax: 48
            saturation: -0.06
        }
    }

    // Véu suave para legibilidade do relógio e do cartão sobre qualquer wallpaper.
    Rectangle {
        anchors.fill: parent
        color: Theme.dark ? "#000000" : "#ffffff"
        opacity: Theme.dark ? 0.30 : 0.18
    }

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop {
                position: 0.0
                color: Theme.dark
                    ? Theme.withAlpha(Theme.bgBase, 0.24)
                    : Theme.withAlpha("#ffffff", 0.22)
            }
            GradientStop { position: 0.45; color: "transparent" }
            GradientStop {
                position: 1.0
                color: Theme.dark
                    ? Theme.withAlpha(Theme.bgBase, 0.42)
                    : Theme.withAlpha("#ffffff", 0.28)
            }
        }
    }

    // Clique em qualquer área vazia fecha menus e devolve o foco ao campo de senha.
    MouseArea {
        anchors.fill: parent
        onClicked: {
            root.closeMenus();
            root.focusInput();
        }
    }

    // ── Relógio + data ─────────────────────────────────────────────────
    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: Math.max(36, Math.round(root.unit * 0.075))
        spacing: 6

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 0

            Text {
                text: root.hours
                color: Theme.textPrimary
                font.family: Theme.fontFamily
                font.pixelSize: root.clockSize
                font.weight: Theme.weightMedium
                font.letterSpacing: -Math.max(1, Math.round(root.clockSize * 0.025))
            }

            Text {
                text: ":"
                color: Theme.withAlpha(Theme.textPrimary, 0.55)
                font.family: Theme.fontFamily
                font.pixelSize: root.clockSize
                font.weight: Theme.weightMedium
                font.letterSpacing: -1
            }

            Text {
                text: root.minutes
                color: Theme.accent
                font.family: Theme.fontFamily
                font.pixelSize: root.clockSize
                font.weight: Theme.weightMedium
                font.letterSpacing: -Math.max(1, Math.round(root.clockSize * 0.025))
            }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: I18n.formatCompactDate(root.now)
            color: Theme.withAlpha(Theme.textPrimary, 0.78)
            font.family: Theme.fontFamily
            font.pixelSize: Theme.subtitleSize
            font.weight: Theme.weightMedium
            font.letterSpacing: 0.4
        }
    }

    // ── Cartão de autenticação ─────────────────────────────────────────
    GlassSurface {
        id: card
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: Math.round(root.unit * 0.06)
        width: Math.min(440, root.width - 64)
        height: cardCol.implicitHeight + 56
        glassRadius: 30
        tint: Theme.glassPopup

        Column {
            id: cardCol
            x: 32
            y: 28
            width: parent.width - 64
            spacing: 12

            Item {
                width: parent.width
                height: 88

                Rectangle {
                    anchors.centerIn: parent
                    width: 84
                    height: 84
                    radius: 42
                    color: Theme.accentContainer
                    border.width: 1
                    border.color: Theme.tabActiveBorder

                    Text {
                        anchors.centerIn: parent
                        text: root.initial
                        color: Theme.accentContainerText
                        font.family: Theme.fontFamily
                        font.pixelSize: 36
                        font.weight: Theme.weightSemibold
                    }
                }

                // Afordância de troca de usuário (só aparece com >1 usuário no greeter).
                Rectangle {
                    visible: root.canChooseUser && root.inputEnabled && !root.busy
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.horizontalCenterOffset: 30
                    anchors.verticalCenterOffset: 30
                    width: 24
                    height: 24
                    radius: 12
                    color: Theme.accentContainer
                    border.width: 1
                    border.color: Theme.tabActiveBorder

                    BitIcon {
                        anchors.centerIn: parent
                        name: "chevron-down"
                        size: 12
                        color: Theme.accentContainerText
                    }
                }

                MouseArea {
                    visible: root.canChooseUser && root.inputEnabled && !root.busy
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.sessionMenuOpen = false;
                        root.userMenuOpen = !root.userMenuOpen;
                    }
                }
            }

            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: root.shownName
                color: Theme.textPrimary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.titleSize
                font.weight: Theme.weightSemibold
                elide: Text.ElideRight
                maximumLineCount: 1
            }

            // Lista de usuários do greeter (abre ao clicar no avatar).
            Column {
                visible: root.userMenuOpen && root.canChooseUser
                width: parent.width
                spacing: 4

                Repeater {
                    model: root.userOptions

                    delegate: Rectangle {
                        id: userOptionRow
                        required property var modelData
                        required property int index
                        width: parent.width
                        height: 38
                        radius: 12
                        color: String(modelData.username) === root.userName
                            ? Theme.accentContainer
                            : (userOptionMouse.containsMouse
                                ? Theme.withAlpha(Theme.textPrimary, 0.08)
                                : "transparent")
                        border.width: String(modelData.username) === root.userName ? 1 : 0
                        border.color: Theme.tabActiveBorder

                        Behavior on color {
                            ColorAnimation {
                                duration: Theme.effectiveDurFast
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Theme.curveStandard
                            }
                        }

                        Text {
                            anchors.left: parent.left
                            anchors.leftMargin: 14
                            anchors.right: parent.right
                            anchors.rightMargin: 14
                            anchors.verticalCenter: parent.verticalCenter
                            text: String(userOptionRow.modelData.name || userOptionRow.modelData.username || "")
                            color: String(userOptionRow.modelData.username) === root.userName
                                ? Theme.accentContainerText
                                : Theme.textPrimary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.compactStrongSize
                            font.weight: Theme.compactStrongWeight
                            elide: Text.ElideRight
                        }

                        MouseArea {
                            id: userOptionMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.userMenuOpen = false;
                                if (String(userOptionRow.modelData.username) !== root.userName)
                                    root.userSelected(String(userOptionRow.modelData.username));
                                else
                                    root.focusInput();
                            }
                        }
                    }
                }
            }

            Rectangle {
                id: fieldBox
                width: parent.width
                height: 48
                radius: 24
                color: Theme.withAlpha(Theme.bgBase, Theme.dark ? 0.30 : 0.18)
                border.width: 1
                border.color: root.errorText.length > 0
                    ? Theme.error
                    : (passwordInput.activeFocus ? Theme.accent : Theme.withAlpha(Theme.outline, 0.9))

                Behavior on border.color {
                    ColorAnimation {
                        duration: Theme.effectiveDurFast
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.curveStandard
                    }
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    spacing: 10

                    BitIcon {
                        name: root.busy ? "sync" : "lock"
                        size: 18
                        color: passwordInput.activeFocus ? Theme.accent : Theme.textSecondary
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        TextInput {
                            id: passwordInput
                            anchors.fill: parent
                            verticalAlignment: TextInput.AlignVCenter
                            color: Theme.textPrimary
                            selectionColor: Theme.accent
                            selectedTextColor: Theme.accentOn
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.subtitleSize
                            font.weight: Theme.weightMedium
                            echoMode: TextInput.Password
                            passwordCharacter: "●"
                            inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                            clip: true
                            enabled: root.inputEnabled && !root.busy
                            onAccepted: root.submit()
                            Keys.onEscapePressed: function(event) {
                                event.accepted = true;
                                root.closeMenus();
                            }
                        }

                        Text {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            visible: passwordInput.text.length === 0
                            text: I18n.tr("auth.passwordPlaceholder")
                            color: Theme.withAlpha(Theme.textSecondary, 0.85)
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.subtitleSize
                            font.weight: Theme.weightRegular
                        }
                    }

                    BitIcon {
                        visible: root.busy
                        name: "sync"
                        size: 16
                        color: Theme.accent

                        RotationAnimator on rotation {
                            from: 0
                            to: 360
                            duration: 900
                            loops: Animation.Infinite
                            running: root.busy
                        }
                    }
                }
            }

            // Caps Lock em dourado (mesma linguagem visual do restante do shell)
            Rectangle {
                visible: root.capsLockOn
                width: capsRow.implicitWidth + 22
                height: 26
                radius: 13
                anchors.horizontalCenter: parent.horizontalCenter
                color: Theme.withAlpha(Theme.gold, 0.14)
                border.width: 1
                border.color: Theme.withAlpha(Theme.gold, 0.45)

                Row {
                    id: capsRow
                    anchors.centerIn: parent
                    spacing: 6

                    BitIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: "keyboard"
                        size: 14
                        color: Theme.gold
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: I18n.tr("auth.capsLock")
                        color: Theme.gold
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.captionSize
                        font.weight: Theme.captionStrongWeight
                    }
                }
            }

            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: root.busy
                    ? I18n.tr("auth.verifying")
                    : (root.errorText.length > 0
                        ? root.errorText
                        : (root.statusText.length > 0
                            ? root.statusText
                            : I18n.tr(root.isGreeter ? "auth.promptGreeter" : "auth.promptLock")))
                color: root.errorText.length > 0 ? Theme.error : Theme.textSecondary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.compactSize
                font.weight: root.errorText.length > 0 ? Theme.compactStrongWeight : Theme.compactWeight
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }

            BitButton {
                width: parent.width
                buttonHeight: 42
                kind: "primary"
                icon: root.busy ? "" : "lock"
                iconSize: 16
                label: root.busy
                    ? I18n.tr("auth.verifying")
                    : I18n.tr(root.isGreeter ? "auth.signIn" : "auth.unlock")
                enabled: root.inputEnabled && !root.busy
                onClicked: root.submit()
            }
        }
    }

    // Seletor de sessão do greeter (pílula acima do canto; só com >1 sessão).
    GlassSurface {
        id: sessionMenu
        visible: root.sessionMenuOpen && root.canChooseSession
        anchors.right: cornerPill.right
        anchors.bottom: cornerPill.top
        anchors.bottomMargin: 8
        width: Math.max(cornerPill.width, 210)
        height: sessionMenuCol.implicitHeight + 16
        glassRadius: 16
        tint: Theme.glassPopup
        z: 20

        Column {
            id: sessionMenuCol
            x: 8
            y: 8
            width: parent.width - 16
            spacing: 2

            Repeater {
                model: root.sessionOptions

                delegate: Rectangle {
                    id: sessionOptionRow
                    required property var modelData
                    required property int index
                    width: parent.width
                    height: 36
                    radius: 10
                    color: index === root.sessionIndex
                        ? Theme.accentContainer
                        : (sessionOptionMouse.containsMouse
                            ? Theme.withAlpha(Theme.textPrimary, 0.08)
                            : "transparent")

                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 12
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        text: String(sessionOptionRow.modelData)
                        color: sessionOptionRow.index === root.sessionIndex
                            ? Theme.accentContainerText
                            : Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.compactStrongSize
                        font.weight: Theme.compactStrongWeight
                        elide: Text.ElideRight
                    }

                    MouseArea {
                        id: sessionOptionMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.sessionMenuOpen = false;
                            root.sessionSelected(sessionOptionRow.index);
                            root.focusInput();
                        }
                    }
                }
            }
        }
    }

    // Pílula inferior direita: layout de teclado no lock; sessão no greeter.
    GlassSurface {
        id: cornerPill
        visible: root.cornerLabel.length > 0
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: 26
        anchors.bottomMargin: 24
        width: cornerRow.implicitWidth + 28
        height: 42
        glassRadius: 14
        tint: Theme.glassPopup

        Row {
            id: cornerRow
            anchors.centerIn: parent
            spacing: 8

            BitIcon {
                visible: root.cornerIcon.length > 0
                anchors.verticalCenter: parent.verticalCenter
                name: root.cornerIcon
                size: 16
                color: Theme.textSecondary
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.cornerLabel
                color: Theme.textPrimary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.compactStrongSize
                font.weight: Theme.compactStrongWeight
            }

            BitIcon {
                visible: root.canChooseSession
                anchors.verticalCenter: parent.verticalCenter
                name: "chevron-down"
                size: 12
                color: Theme.textSecondary
            }
        }

        MouseArea {
            visible: root.canChooseSession && root.inputEnabled && !root.busy
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                root.userMenuOpen = false;
                root.sessionMenuOpen = !root.sessionMenuOpen;
            }
        }
    }
}
