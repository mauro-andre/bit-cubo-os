import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../bitcubo-ui"

// Mouse e touchpad: escreve os blocos mouse/touchpad do input.kdl do niri
// (via `bitcubo-shell input set`) e recarrega a configuração ao vivo.
Column {
    id: root

    readonly property string shellCli: Quickshell.env("BITCUBO_SHELL_CLI") || "bitcubo-shell"
    property var mouse: ({
        "accelSpeed": 0.0,
        "accelProfile": "default",
        "naturalScroll": false,
        "scrollFactor": 1.0,
        "scrollMethod": "default",
        "leftHanded": false,
        "middleEmulation": false
    })
    property var touchpad: ({
        "tap": false,
        "accelSpeed": 0.0,
        "accelProfile": "default",
        "naturalScroll": false,
        "scrollFactor": 1.0,
        "scrollMethod": "default",
        "clickMethod": "default",
        "tapAndDrag": true,
        "dragLock": false,
        "disableWhileTyping": false,
        "disableOnExternalMouse": false,
        "middleEmulation": false,
        "leftHanded": false,
        "pinchSensitivity": 1.0
    })
    property bool loaded: false
    property string errorText: ""
    property bool _getRunning: false
    property bool _setRunning: false
    property var _pending: []

    readonly property var profileOptions: [
        { "value": "default", "label": I18n.tr("settings.inputProfileDefault") },
        { "value": "adaptive", "label": I18n.tr("settings.inputProfileAdaptive") },
        { "value": "flat", "label": I18n.tr("settings.inputProfileFlat") }
    ]
    readonly property var mouseScrollOptions: [
        { "value": "default", "label": I18n.tr("settings.inputScrollDefault") },
        { "value": "no-scroll", "label": I18n.tr("settings.inputScrollDisabled") },
        { "value": "on-button-down", "label": I18n.tr("settings.inputScrollOnButtonDown") }
    ]
    readonly property var touchpadScrollOptions: [
        { "value": "default", "label": I18n.tr("settings.inputScrollDefault") },
        { "value": "two-finger", "label": I18n.tr("settings.inputScrollTwoFinger") },
        { "value": "edge", "label": I18n.tr("settings.inputScrollEdge") },
        { "value": "no-scroll", "label": I18n.tr("settings.inputScrollDisabled") },
        { "value": "on-button-down", "label": I18n.tr("settings.inputScrollOnButtonDown") }
    ]
    readonly property var clickOptions: [
        { "value": "default", "label": I18n.tr("settings.inputClickDefault") },
        { "value": "button-areas", "label": I18n.tr("settings.inputClickButtonAreas") },
        { "value": "clickfinger", "label": I18n.tr("settings.inputClickClickfinger") }
    ]

    width: parent ? parent.width : 0
    spacing: 14

    onVisibleChanged: {
        if (visible)
            root.refresh();
    }
    Component.onCompleted: {
        if (root.visible)
            root.refresh();
    }

    function optionLabel(options, value) {
        for (var i = 0; i < options.length; i++) {
            if (String(options[i].value) === String(value))
                return String(options[i].label);
        }
        return String(value || "");
    }

    function signed(v) {
        var n = Number(v);
        if (!isFinite(n))
            n = 0;
        return (n > 0 ? "+" : "") + n.toFixed(1);
    }

    function times(v) {
        var n = Number(v);
        if (!isFinite(n))
            n = 1;
        return n.toFixed(1) + "×";
    }

    function rounded(v) {
        return Math.round(Number(v) * 10) / 10;
    }

    function refresh() {
        if (root._getRunning)
            return;
        root._getRunning = true;
        getProc.running = true;
    }

    function patch(device, key, value) {
        var src = device === "mouse" ? root.mouse : root.touchpad;
        var next = {};
        for (var k in src)
            next[k] = src[k];
        next[key] = value;
        if (device === "mouse")
            root.mouse = next;
        else
            root.touchpad = next;
    }

    function enqueueSet(device, key, value) {
        var q = root._pending.slice();
        q.push([String(device), String(key), String(value)]);
        root._pending = q;
        root._runNextSet();
        root.patch(device, key, value);
    }

    function _runNextSet() {
        if (root._setRunning || root._pending.length === 0)
            return;
        var item = root._pending[0];
        root._pending = root._pending.slice(1);
        root._setRunning = true;
        setProc.command = [root.shellCli, "input", "set", item[0], item[1], item[2]];
        setProc.running = true;
    }

    function setBool(device, key, value) {
        root.enqueueSet(device, key, value === true ? "true" : "false");
    }

    function setNumber(device, key, value) {
        root.enqueueSet(device, key, String(root.rounded(value)));
    }

    function setText(device, key, value) {
        root.enqueueSet(device, key, String(value));
    }

    property Process getProc: Process {
        command: [root.shellCli, "input", "get", "--json"]
        stdout: StdioCollector {
            id: getOut
            onStreamFinished: {}
        }
        stderr: StdioCollector {
            id: getErr
            onStreamFinished: {}
        }
        onExited: function(exitCode) {
            root._getRunning = false;
            if (exitCode !== 0) {
                var raw = String(getErr.text || getOut.text || "").trim();
                var lines = raw.split("\n");
                root.errorText = lines.length > 0 ? String(lines[lines.length - 1] || "") : "";
                return;
            }
            try {
                var data = JSON.parse(String(getOut.text || "{}"));
                if (data && typeof data === "object") {
                    if (data.mouse && typeof data.mouse === "object")
                        root.mouse = data.mouse;
                    if (data.touchpad && typeof data.touchpad === "object")
                        root.touchpad = data.touchpad;
                    root.loaded = true;
                    root.errorText = "";
                }
            } catch (e) {
                root.errorText = String(e);
            }
        }
    }

    property Process setProc: Process {
        command: []
        stdout: StdioCollector {
            id: setOut
            onStreamFinished: {}
        }
        stderr: StdioCollector {
            id: setErr
            onStreamFinished: {}
        }
        onExited: function(exitCode) {
            root._setRunning = false;
            if (exitCode !== 0) {
                var raw = String(setErr.text || setOut.text || "").trim();
                var lines = raw.split("\n");
                root.errorText = lines.length > 0 ? String(lines[lines.length - 1] || "") : "";
            } else {
                root.errorText = "";
            }
            if (root._pending.length > 0)
                root._runNextSet();
            else
                root.refresh();
        }
    }

    Text {
        width: parent.width
        text: I18n.tr("settings.sectionInput")
        color: Theme.textSecondary
        font.family: Theme.fontFamily
        font.pixelSize: Theme.captionSize
        font.weight: Theme.captionStrongWeight
        font.letterSpacing: 0.6
        font.capitalization: Font.AllUppercase
    }

    Text {
        width: parent.width
        text: I18n.tr("settings.inputDesc")
        color: Theme.textSecondary
        font.family: Theme.fontFamily
        font.pixelSize: Theme.compactSize
        font.weight: Theme.compactWeight
        wrapMode: Text.WordWrap
    }

    Text {
        visible: root.errorText.length > 0
        width: parent.width
        text: root.errorText
        color: Theme.error
        font.family: Theme.fontFamily
        font.pixelSize: Theme.captionSize
        font.weight: Theme.captionStrongWeight
        wrapMode: Text.WordWrap
    }

    // ── Mouse ──────────────────────────────────────────────────────────
    Rectangle {
        width: parent.width
        height: mouseCol.implicitHeight + 28
        radius: Theme.radiusLg
        color: Theme.withAlpha(Theme.bgHigh, 0.35)
        border.width: 1
        border.color: Theme.withAlpha(Theme.outline, 0.55)

        Column {
            id: mouseCol
            x: 14
            y: 14
            width: parent.width - 28
            spacing: 14

            RowLayout {
                width: parent.width
                spacing: 8

                BitIcon {
                    name: "options"
                    size: 18
                    color: Theme.accent
                }

                Text {
                    Layout.fillWidth: true
                    text: I18n.tr("settings.inputMouse")
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.bodyStrongSize
                    font.weight: Theme.bodyStrongWeight
                }
            }

            RowLayout {
                width: parent.width
                spacing: 12

                Text {
                    Layout.fillWidth: true
                    text: I18n.tr("settings.inputPointerSpeed")
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.compactStrongSize
                    font.weight: Theme.compactStrongWeight
                }

                BitSlider {
                    width: 200
                    from: -1.0
                    to: 1.0
                    stepSize: 0.1
                    value: Number(root.mouse.accelSpeed) || 0
                    onMoved: function(value) {
                        root.patch("mouse", "accelSpeed", root.rounded(value));
                    }
                    onReleased: root.setNumber("mouse", "accelSpeed", root.mouse.accelSpeed)
                }

                Text {
                    width: 48
                    horizontalAlignment: Text.AlignRight
                    text: root.signed(root.mouse.accelSpeed)
                    color: Theme.accent
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.compactStrongSize
                    font.weight: Theme.compactStrongWeight
                }
            }

            RowLayout {
                width: parent.width
                spacing: 12

                Column {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        text: I18n.tr("settings.inputAccelProfile")
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.compactStrongSize
                        font.weight: Theme.compactStrongWeight
                    }

                    Text {
                        width: parent.width
                        text: I18n.tr("settings.inputAccelProfileDesc")
                        color: Theme.textSecondary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.captionSize
                        font.weight: Theme.captionWeight
                        wrapMode: Text.WordWrap
                    }
                }

                BitSelect {
                    width: 180
                    buttonHeight: 34
                    options: root.profileOptions
                    selectedValue: String(root.mouse.accelProfile || "default")
                    valueLabel: root.optionLabel(root.profileOptions, String(root.mouse.accelProfile || "default"))
                    onSelected: function(value) {
                        root.setText("mouse", "accelProfile", value);
                    }
                }
            }

            RowLayout {
                width: parent.width
                spacing: 12

                Text {
                    Layout.fillWidth: true
                    text: I18n.tr("settings.inputNaturalScroll")
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.compactStrongSize
                    font.weight: Theme.compactStrongWeight
                }

                BitSwitch {
                    checked: root.mouse.naturalScroll === true
                    onToggled: function(value) {
                        root.setBool("mouse", "naturalScroll", value);
                    }
                }
            }

            RowLayout {
                width: parent.width
                spacing: 12

                Text {
                    Layout.fillWidth: true
                    text: I18n.tr("settings.inputScrollSpeed")
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.compactStrongSize
                    font.weight: Theme.compactStrongWeight
                }

                BitSlider {
                    width: 200
                    from: 0.1
                    to: 3.0
                    stepSize: 0.1
                    value: Number(root.mouse.scrollFactor) || 1.0
                    onMoved: function(value) {
                        root.patch("mouse", "scrollFactor", root.rounded(value));
                    }
                    onReleased: root.setNumber("mouse", "scrollFactor", root.mouse.scrollFactor)
                }

                Text {
                    width: 48
                    horizontalAlignment: Text.AlignRight
                    text: root.times(root.mouse.scrollFactor)
                    color: Theme.accent
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.compactStrongSize
                    font.weight: Theme.compactStrongWeight
                }
            }

            RowLayout {
                width: parent.width
                spacing: 12

                Text {
                    Layout.fillWidth: true
                    text: I18n.tr("settings.inputScrollMethod")
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.compactStrongSize
                    font.weight: Theme.compactStrongWeight
                }

                BitSelect {
                    width: 180
                    buttonHeight: 34
                    options: root.mouseScrollOptions
                    selectedValue: String(root.mouse.scrollMethod || "default")
                    valueLabel: root.optionLabel(root.mouseScrollOptions, String(root.mouse.scrollMethod || "default"))
                    onSelected: function(value) {
                        root.setText("mouse", "scrollMethod", value);
                    }
                }
            }

            RowLayout {
                width: parent.width
                spacing: 12

                Text {
                    Layout.fillWidth: true
                    text: I18n.tr("settings.inputLeftHanded")
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.compactStrongSize
                    font.weight: Theme.compactStrongWeight
                }

                BitSwitch {
                    checked: root.mouse.leftHanded === true
                    onToggled: function(value) {
                        root.setBool("mouse", "leftHanded", value);
                    }
                }
            }

            RowLayout {
                width: parent.width
                spacing: 12

                Text {
                    Layout.fillWidth: true
                    text: I18n.tr("settings.inputMiddleEmulation")
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.compactStrongSize
                    font.weight: Theme.compactStrongWeight
                }

                BitSwitch {
                    checked: root.mouse.middleEmulation === true
                    onToggled: function(value) {
                        root.setBool("mouse", "middleEmulation", value);
                    }
                }
            }
        }
    }

    // ── Touchpad ───────────────────────────────────────────────────────
    Rectangle {
        width: parent.width
        height: touchpadCol.implicitHeight + 28
        radius: Theme.radiusLg
        color: Theme.withAlpha(Theme.bgHigh, 0.35)
        border.width: 1
        border.color: Theme.withAlpha(Theme.outline, 0.55)

        Column {
            id: touchpadCol
            x: 14
            y: 14
            width: parent.width - 28
            spacing: 14

            RowLayout {
                width: parent.width
                spacing: 8

                BitIcon {
                    name: "options"
                    size: 18
                    color: Theme.accent
                }

                Text {
                    Layout.fillWidth: true
                    text: I18n.tr("settings.inputTouchpad")
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.bodyStrongSize
                    font.weight: Theme.bodyStrongWeight
                }
            }

            RowLayout {
                width: parent.width
                spacing: 12

                Text {
                    Layout.fillWidth: true
                    text: I18n.tr("settings.inputTapToClick")
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.compactStrongSize
                    font.weight: Theme.compactStrongWeight
                }

                BitSwitch {
                    checked: root.touchpad.tap === true
                    onToggled: function(value) {
                        root.setBool("touchpad", "tap", value);
                    }
                }
            }

            RowLayout {
                width: parent.width
                spacing: 12

                Text {
                    Layout.fillWidth: true
                    text: I18n.tr("settings.inputPointerSpeed")
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.compactStrongSize
                    font.weight: Theme.compactStrongWeight
                }

                BitSlider {
                    width: 200
                    from: -1.0
                    to: 1.0
                    stepSize: 0.1
                    value: Number(root.touchpad.accelSpeed) || 0
                    onMoved: function(value) {
                        root.patch("touchpad", "accelSpeed", root.rounded(value));
                    }
                    onReleased: root.setNumber("touchpad", "accelSpeed", root.touchpad.accelSpeed)
                }

                Text {
                    width: 48
                    horizontalAlignment: Text.AlignRight
                    text: root.signed(root.touchpad.accelSpeed)
                    color: Theme.accent
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.compactStrongSize
                    font.weight: Theme.compactStrongWeight
                }
            }

            RowLayout {
                width: parent.width
                spacing: 12

                Text {
                    Layout.fillWidth: true
                    text: I18n.tr("settings.inputNaturalScroll")
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.compactStrongSize
                    font.weight: Theme.compactStrongWeight
                }

                BitSwitch {
                    checked: root.touchpad.naturalScroll === true
                    onToggled: function(value) {
                        root.setBool("touchpad", "naturalScroll", value);
                    }
                }
            }

            RowLayout {
                width: parent.width
                spacing: 12

                Text {
                    Layout.fillWidth: true
                    text: I18n.tr("settings.inputScrollSpeed")
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.compactStrongSize
                    font.weight: Theme.compactStrongWeight
                }

                BitSlider {
                    width: 200
                    from: 0.1
                    to: 3.0
                    stepSize: 0.1
                    value: Number(root.touchpad.scrollFactor) || 1.0
                    onMoved: function(value) {
                        root.patch("touchpad", "scrollFactor", root.rounded(value));
                    }
                    onReleased: root.setNumber("touchpad", "scrollFactor", root.touchpad.scrollFactor)
                }

                Text {
                    width: 48
                    horizontalAlignment: Text.AlignRight
                    text: root.times(root.touchpad.scrollFactor)
                    color: Theme.accent
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.compactStrongSize
                    font.weight: Theme.compactStrongWeight
                }
            }

            RowLayout {
                width: parent.width
                spacing: 12

                Text {
                    Layout.fillWidth: true
                    text: I18n.tr("settings.inputPinchSensitivity")
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.compactStrongSize
                    font.weight: Theme.compactStrongWeight
                }

                BitSlider {
                    width: 200
                    from: 0.1
                    to: 3.0
                    stepSize: 0.1
                    value: Number(root.touchpad.pinchSensitivity) || 1.0
                    onMoved: function(value) {
                        root.patch("touchpad", "pinchSensitivity", root.rounded(value));
                    }
                    onReleased: root.setNumber("touchpad", "pinchSensitivity", root.touchpad.pinchSensitivity)
                }

                Text {
                    width: 48
                    horizontalAlignment: Text.AlignRight
                    text: root.times(root.touchpad.pinchSensitivity)
                    color: Theme.accent
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.compactStrongSize
                    font.weight: Theme.compactStrongWeight
                }
            }

            RowLayout {
                width: parent.width
                spacing: 12

                Text {
                    Layout.fillWidth: true
                    text: I18n.tr("settings.inputAccelProfile")
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.compactStrongSize
                    font.weight: Theme.compactStrongWeight
                }

                BitSelect {
                    width: 180
                    buttonHeight: 34
                    options: root.profileOptions
                    selectedValue: String(root.touchpad.accelProfile || "default")
                    valueLabel: root.optionLabel(root.profileOptions, String(root.touchpad.accelProfile || "default"))
                    onSelected: function(value) {
                        root.setText("touchpad", "accelProfile", value);
                    }
                }
            }

            RowLayout {
                width: parent.width
                spacing: 12

                Text {
                    Layout.fillWidth: true
                    text: I18n.tr("settings.inputScrollMethod")
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.compactStrongSize
                    font.weight: Theme.compactStrongWeight
                }

                BitSelect {
                    width: 180
                    buttonHeight: 34
                    options: root.touchpadScrollOptions
                    selectedValue: String(root.touchpad.scrollMethod || "default")
                    valueLabel: root.optionLabel(root.touchpadScrollOptions, String(root.touchpad.scrollMethod || "default"))
                    onSelected: function(value) {
                        root.setText("touchpad", "scrollMethod", value);
                    }
                }
            }

            RowLayout {
                width: parent.width
                spacing: 12

                Text {
                    Layout.fillWidth: true
                    text: I18n.tr("settings.inputClickMethod")
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.compactStrongSize
                    font.weight: Theme.compactStrongWeight
                }

                BitSelect {
                    width: 180
                    buttonHeight: 34
                    options: root.clickOptions
                    selectedValue: String(root.touchpad.clickMethod || "default")
                    valueLabel: root.optionLabel(root.clickOptions, String(root.touchpad.clickMethod || "default"))
                    onSelected: function(value) {
                        root.setText("touchpad", "clickMethod", value);
                    }
                }
            }

            RowLayout {
                width: parent.width
                spacing: 12

                Text {
                    Layout.fillWidth: true
                    text: I18n.tr("settings.inputTapAndDrag")
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.compactStrongSize
                    font.weight: Theme.compactStrongWeight
                }

                BitSwitch {
                    checked: root.touchpad.tapAndDrag === true
                    onToggled: function(value) {
                        root.setBool("touchpad", "tapAndDrag", value);
                    }
                }
            }

            RowLayout {
                width: parent.width
                spacing: 12

                Text {
                    Layout.fillWidth: true
                    text: I18n.tr("settings.inputDragLock")
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.compactStrongSize
                    font.weight: Theme.compactStrongWeight
                }

                BitSwitch {
                    checked: root.touchpad.dragLock === true
                    onToggled: function(value) {
                        root.setBool("touchpad", "dragLock", value);
                    }
                }
            }

            RowLayout {
                width: parent.width
                spacing: 12

                Text {
                    Layout.fillWidth: true
                    text: I18n.tr("settings.inputDisableWhileTyping")
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.compactStrongSize
                    font.weight: Theme.compactStrongWeight
                }

                BitSwitch {
                    checked: root.touchpad.disableWhileTyping === true
                    onToggled: function(value) {
                        root.setBool("touchpad", "disableWhileTyping", value);
                    }
                }
            }

            RowLayout {
                width: parent.width
                spacing: 12

                Text {
                    Layout.fillWidth: true
                    text: I18n.tr("settings.inputDisableOnExternalMouse")
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.compactStrongSize
                    font.weight: Theme.compactStrongWeight
                }

                BitSwitch {
                    checked: root.touchpad.disableOnExternalMouse === true
                    onToggled: function(value) {
                        root.setBool("touchpad", "disableOnExternalMouse", value);
                    }
                }
            }

            RowLayout {
                width: parent.width
                spacing: 12

                Text {
                    Layout.fillWidth: true
                    text: I18n.tr("settings.inputMiddleEmulation")
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.compactStrongSize
                    font.weight: Theme.compactStrongWeight
                }

                BitSwitch {
                    checked: root.touchpad.middleEmulation === true
                    onToggled: function(value) {
                        root.setBool("touchpad", "middleEmulation", value);
                    }
                }
            }

            RowLayout {
                width: parent.width
                spacing: 12

                Text {
                    Layout.fillWidth: true
                    text: I18n.tr("settings.inputLeftHanded")
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.compactStrongSize
                    font.weight: Theme.compactStrongWeight
                }

                BitSwitch {
                    checked: root.touchpad.leftHanded === true
                    onToggled: function(value) {
                        root.setBool("touchpad", "leftHanded", value);
                    }
                }
            }
        }
    }

    Text {
        width: parent.width
        text: I18n.tr("settings.inputHint")
        color: Theme.textSecondary
        font.family: Theme.fontFamily
        font.pixelSize: Theme.captionSize
        font.weight: Theme.captionWeight
        wrapMode: Text.WordWrap
    }
}
