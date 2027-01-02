import QtQuick
import QtQuick.Layouts
import "../bitcubo-ui"

// Energia: tempos de bloqueio, desligar telas, desligar após bloquear e
// suspender, separados para tomada (AC) e bateria — inspirado no DMS.
Column {
    id: root

    property string powerSource: "ac"
    readonly property string effectiveSource: SystemStatus.batteryVisible ? root.powerSource : "ac"
    readonly property var section: {
        var p = Config.powerData;
        var s = p && p[root.effectiveSource];
        return (s && typeof s === "object") ? s : ({});
    }

    readonly property var timeoutValues: [0, 15, 30, 60, 120, 180, 300, 600, 900, 1200, 1800, 3600, 5400, 7200, 10800]
    readonly property var timeoutOptions: {
        var out = [];
        for (var i = 0; i < root.timeoutValues.length; i++) {
            var v = root.timeoutValues[i];
            out.push({ "value": v, "label": root.timeoutLabel(v) });
        }
        return out;
    }
    readonly property var behaviorOptions: {
        var out = [{ "value": "suspend", "label": I18n.tr("settings.powerSuspendOption") }];
        if (SystemStatus.hibernateSupported) {
            out.push({ "value": "hibernate", "label": I18n.tr("settings.powerHibernateOption") });
            out.push({ "value": "suspend-then-hibernate", "label": I18n.tr("settings.powerSuspendThenHibernateOption") });
        }
        return out;
    }

    width: parent ? parent.width : 0
    spacing: 14

    Component.onCompleted: {
        if (SystemStatus.onBattery && SystemStatus.batteryVisible)
            root.powerSource = "battery";
    }

    function timeoutLabel(seconds) {
        var s = Number(seconds) || 0;
        if (s <= 0)
            return I18n.tr("settings.idleNever");
        if (s < 60)
            return String(s) + " s";
        if (s < 3600) {
            var m = Math.round(s / 60);
            return String(m) + " min";
        }
        var h = s / 3600;
        var txt = (h === Math.round(h)) ? String(h) : String(h.toFixed(1)).replace(".", ",");
        return txt + " h";
    }

    function timeoutText(field) {
        return root.timeoutLabel(Number(root.section[field]) || 0);
    }

    function behaviorText() {
        var b = String(root.section.suspendBehavior || "suspend");
        for (var i = 0; i < root.behaviorOptions.length; i++) {
            if (String(root.behaviorOptions[i].value) === b)
                return String(root.behaviorOptions[i].label);
        }
        return I18n.tr("settings.powerSuspendOption");
    }

    Text {
        width: parent.width
        text: I18n.tr("settings.sectionPower")
        color: Theme.textSecondary
        font.family: Theme.fontFamily
        font.pixelSize: Theme.captionSize
        font.weight: Theme.captionStrongWeight
        font.letterSpacing: 0.6
        font.capitalization: Font.AllUppercase
    }

    Text {
        width: parent.width
        text: I18n.tr("settings.powerDesc")
        color: Theme.textSecondary
        font.family: Theme.fontFamily
        font.pixelSize: Theme.compactSize
        font.weight: Theme.compactWeight
        wrapMode: Text.WordWrap
    }

    Rectangle {
        width: parent.width
        height: powerCardCol.implicitHeight + 28
        radius: Theme.radiusLg
        color: Theme.withAlpha(Theme.bgHigh, 0.35)
        border.width: 1
        border.color: Theme.withAlpha(Theme.outline, 0.55)

        Column {
            id: powerCardCol
            x: 14
            y: 14
            width: parent.width - 28
            spacing: 14

            RowLayout {
                visible: SystemStatus.batteryVisible
                width: parent.width
                spacing: 12

                Column {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        text: I18n.tr("settings.powerSource")
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.bodyStrongSize
                        font.weight: Theme.bodyStrongWeight
                    }

                    Text {
                        width: parent.width
                        text: I18n.tr("settings.powerSourceDesc")
                        color: Theme.textSecondary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.captionSize
                        font.weight: Theme.captionWeight
                        wrapMode: Text.WordWrap
                    }
                }

                Row {
                    spacing: 6

                    BitChip {
                        label: I18n.tr("settings.powerSourceAc")
                        icon: "power"
                        selected: root.effectiveSource === "ac"
                        chipHeight: 30
                        onClicked: root.powerSource = "ac"
                    }

                    BitChip {
                        label: I18n.tr("settings.powerSourceBattery")
                        icon: "battery"
                        selected: root.effectiveSource === "battery"
                        chipHeight: 30
                        onClicked: root.powerSource = "battery"
                    }
                }
            }

            Text {
                visible: !SystemStatus.batteryVisible
                width: parent.width
                text: I18n.tr("settings.powerNoBattery")
                color: Theme.textSecondary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.captionSize
                font.weight: Theme.captionWeight
                wrapMode: Text.WordWrap
            }

            // Bloquear automaticamente
            RowLayout {
                width: parent.width
                spacing: 12

                Column {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        text: I18n.tr("settings.powerLockAfter")
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.bodyStrongSize
                        font.weight: Theme.bodyStrongWeight
                    }

                    Text {
                        width: parent.width
                        text: I18n.tr("settings.powerLockAfterDesc")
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
                    options: root.timeoutOptions
                    selectedValue: Number(root.section.lockSeconds) || 0
                    valueLabel: root.timeoutText("lockSeconds")
                    onSelected: function(value) {
                        Config.setPowerTimeout(root.effectiveSource, "lockSeconds", Number(value));
                    }
                }
            }

            // Desligar telas
            RowLayout {
                width: parent.width
                spacing: 12

                Column {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        text: I18n.tr("settings.powerDisplayOffAfter")
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.bodyStrongSize
                        font.weight: Theme.bodyStrongWeight
                    }

                    Text {
                        width: parent.width
                        text: I18n.tr("settings.powerDisplayOffAfterDesc")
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
                    options: root.timeoutOptions
                    selectedValue: Number(root.section.displayOffSeconds) || 0
                    valueLabel: root.timeoutText("displayOffSeconds")
                    onSelected: function(value) {
                        Config.setPowerTimeout(root.effectiveSource, "displayOffSeconds", Number(value));
                    }
                }
            }

            // Desligar telas após bloquear
            RowLayout {
                width: parent.width
                spacing: 12

                Column {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        text: I18n.tr("settings.powerPostLockDisplayOff")
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.bodyStrongSize
                        font.weight: Theme.bodyStrongWeight
                    }

                    Text {
                        width: parent.width
                        text: I18n.tr("settings.powerPostLockDisplayOffDesc")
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
                    options: root.timeoutOptions
                    selectedValue: Number(root.section.displayOffAfterLockSeconds) || 0
                    valueLabel: root.timeoutText("displayOffAfterLockSeconds")
                    onSelected: function(value) {
                        Config.setPowerTimeout(root.effectiveSource, "displayOffAfterLockSeconds", Number(value));
                    }
                }
            }

            // Suspender
            RowLayout {
                width: parent.width
                spacing: 12

                Column {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        text: I18n.tr("settings.powerSuspendAfter")
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.bodyStrongSize
                        font.weight: Theme.bodyStrongWeight
                    }

                    Text {
                        width: parent.width
                        text: I18n.tr("settings.powerSuspendAfterDesc")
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
                    options: root.timeoutOptions
                    selectedValue: Number(root.section.suspendSeconds) || 0
                    valueLabel: root.timeoutText("suspendSeconds")
                    onSelected: function(value) {
                        Config.setPowerTimeout(root.effectiveSource, "suspendSeconds", Number(value));
                    }
                }
            }

            // Comportamento do suspend
            RowLayout {
                width: parent.width
                spacing: 12

                Column {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        text: I18n.tr("settings.powerSuspendBehavior")
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.bodyStrongSize
                        font.weight: Theme.bodyStrongWeight
                    }

                    Text {
                        width: parent.width
                        text: SystemStatus.hibernateSupported
                            ? I18n.tr("settings.powerSuspendBehaviorDesc")
                            : I18n.tr("settings.powerHibernateUnavailable")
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
                    enabled: SystemStatus.hibernateSupported
                    options: root.behaviorOptions
                    selectedValue: String(root.section.suspendBehavior || "suspend")
                    valueLabel: root.behaviorText()
                    onSelected: function(value) {
                        Config.setPowerSuspendBehavior(root.effectiveSource, String(value));
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 1
                color: Theme.separator
                opacity: 0.7
            }

            RowLayout {
                width: parent.width
                spacing: 12

                Column {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        text: I18n.tr("settings.powerLockBeforeSuspend")
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.bodyStrongSize
                        font.weight: Theme.bodyStrongWeight
                    }

                    Text {
                        width: parent.width
                        text: I18n.tr("settings.powerLockBeforeSuspendDesc")
                        color: Theme.textSecondary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.captionSize
                        font.weight: Theme.captionWeight
                        wrapMode: Text.WordWrap
                    }
                }

                BitSwitch {
                    checked: Config.lockBeforeSuspend
                    onToggled: function(value) {
                        Config.setLockBeforeSuspend(value);
                    }
                }
            }
        }
    }

    Text {
        width: parent.width
        text: I18n.tr("settings.powerHint")
        color: Theme.textSecondary
        font.family: Theme.fontFamily
        font.pixelSize: Theme.captionSize
        font.weight: Theme.captionWeight
        wrapMode: Text.WordWrap
    }
}
