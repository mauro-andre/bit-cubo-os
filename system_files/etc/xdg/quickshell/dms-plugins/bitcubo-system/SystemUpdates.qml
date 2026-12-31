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
// A atualização roda com `uupd --json` e o progresso é lido dos registros JSON
// (overall/stage), mostrando barra de progresso + etapa atual no painel.
PluginComponent {
    id: root

    property bool staged: false
    property string version: "?"
    property string stagedVersion: ""
    property string busy: ""
    property string busyMode: "" // "verify" | "update" | ""
    property real progress: 0 // 0..100
    property bool progressIndeterminate: false
    property string stageText: ""
    property bool failed: false
    property string errorText: ""
    property string logText: ""
    property string currentDigest: ""
    property bool verifyDone: false
    property bool updateAvailable: false
    property string latestVersion: ""
    property string latestDigest: ""
    property string latestSize: ""
    property string verifyRaw: ""
    // Ação escolhida durante a atualização: "" (nada), "reboot" ou "poweroff".
    property string postUpdateAction: ""
    property int postActionSeconds: 0

    // Translations: pt-BR/pt use the plugin catalog; all other locales fall back to English.
    function tr(term) {
        var args = Array.prototype.slice.call(arguments, 1);
        var candidates = (typeof I18n.localeCandidates === "function") ? I18n.localeCandidates() : [];
        var isPt = false;
        if (candidates.length > 0) {
            for (var i = 0; i < candidates.length; i++) {
                if (String(candidates[i]).toLowerCase().indexOf("pt") === 0) {
                    isPt = true;
                    break;
                }
            }
        } else {
            var locale = String((typeof SessionData !== "undefined" && SessionData.locale) || Qt.locale().name || "").toLowerCase();
            isPt = locale.indexOf("pt") === 0;
        }
        var value = isPt ? I18n.trFor("bitcuboSystem", term) : term;
        for (var j = 0; j < args.length; j++)
            value = value.arg(args[j]);
        return value;
    }

    property bool sawSuccess: false
    property bool sawUpdateError: false
    property bool authFailed: false

    readonly property string busyLabel: {
        var pct = (busyMode === "update" && !progressIndeterminate)
            ? " · " + Math.round(progress) + "%"
            : "";
        return busy + pct;
    }

    readonly property string checkTitle: {
        if (root.staged)
            return root.tr("Update ready to apply");
        if (root.verifyDone)
            return root.updateAvailable ? root.tr("New version available") : root.tr("You are on the latest version");
        return root.tr("System updates");
    }

    readonly property string checkDetail: {
        if (root.staged)
            return root.tr("New image: %1 · reboot to use it", root.stagedVersion);
        if (root.verifyDone) {
            if (root.updateAvailable) {
                var detail = root.tr("Available: %1", root.latestVersion);
                if (root.latestSize.length > 0)
                    detail += " · " + root.latestSize;
                detail += root.tr(" · installed version: %1", root.version);
                return detail;
            }
            return root.tr("Installed version: %1 · you can still use Update anyway to reapply/update packages.", root.version);
        }
        return root.tr("Use Verify to check the latest version on the server.");
    }

    function tail(text, n) {
        var s = String(text || "").trim();
        if (s.length > n)
            return "…" + s.slice(s.length - n);
        return s;
    }

    function appendDetail(text) {
        var line = String(text || "").trim();
        if (line.length === 0)
            return;
        root.logText = root.tail(root.logText ? root.logText + "\n" + line : line, 1400);
    }

    function moduleLabel(title) {
        var s = String(title || "").toLowerCase();
        if (s === "system")
            return root.tr("System");
        if (s === "flatpak")
            return "Flatpak";
        if (s === "firmware")
            return "Firmware";
        if (s === "brew")
            return "Homebrew";
        if (s === "distrobox")
            return "Distrobox";
        return String(title || "");
    }

    function stageLabel(description) {
        var s = String(description || "").trim();
        var map = {
            "Bootc": "bootc",
            "Downloading": "downloading image",
            "Importing": "importing layers",
            "Deploying": "applying deploy",
            "Loading": "loading",
            "System Apps": "system apps",
            "Firmware Update Notification": "checking firmware",
            "Waiting for network connectivity": "waiting for network",
            "Hardware checks passed": "checking hardware"
        };
        if (s.indexOf("Apps for User:") === 0)
            return root.tr("User apps: %1", s.slice("Apps for User:".length).trim());
        if (map[s])
            return root.tr(map[s]);
        return s;
    }

    function friendlyError(rec, detail) {
        var msg = String((rec && rec.msg) || "");
        var all = (msg + " " + String(detail || "")).toLowerCase();
        if (all.indexOf("failed to init config") >= 0 || all.indexOf("invalid keys") >= 0)
            return root.tr("Invalid uupd configuration — see details below.");
        if (all.indexOf("hardware checks failed") >= 0)
            return root.tr("Update postponed by hardware checks (battery/CPU/network).");
        if (all.indexOf("metered") >= 0)
            return root.tr("Metered network: update postponed.");
        if (all.indexOf("already in progress") >= 0)
            return root.tr("An update is already in progress.");
        if (all.indexOf("dismissed") >= 0 || all.indexOf("not authorized") >= 0)
            return root.tr("Authentication cancelled — try again.");
        if (msg === "module_fail") {
            var m = String((rec && rec.module) || "").trim();
            var c = String((rec && rec.context) || "").trim();
            var where = [m, c].filter(function(x) { return x.length > 0; }).join(" · ");
            return root.tr("Update failed") + (where ? " (" + where + ")." : ".");
        }
        if (msg.length > 0)
            return root.tr("Update failed: %1", msg);
        return root.tr("Update failed.");
    }

    function parseCheckOutput(raw) {
        var s = String(raw || "");
        var mver = s.match(/Version:\s*([^\s]+)/);
        var mdig = s.match(/Digest:\s*([^\s]+)/);
        var msize = s.match(/Total new layers:[^\n]*?Size:\s*([^\n]+)/);
        root.verifyDone = true;
        if (mver && mver[1].length > 0) {
            root.latestVersion = mver[1];
            root.latestDigest = mdig ? mdig[1] : "";
            root.latestSize = msize ? msize[1].replace(/\s+/g, " ").trim() : "";
            root.updateAvailable = (root.latestVersion !== root.version);
        } else {
            root.latestVersion = root.version;
            root.latestDigest = root.currentDigest;
            root.latestSize = "";
            root.updateAvailable = false;
        }
    }

    function refresh() {
        if (statusProc.running)
            return;
        statusProc.running = true;
    }

    function onVerify() {
        if (verifyProc.running || updateProc.running)
            return;
        busy = root.tr("Checking…");
        busyMode = "verify";
        progress = 0;
        progressIndeterminate = true;
        stageText = root.tr("Checking latest version on server…");
        failed = false;
        errorText = "";
        logText = "";
        verifyRaw = "";
        verifyDone = false;
        updateAvailable = false;
        latestVersion = "";
        latestDigest = "";
        latestSize = "";
        verifyProc.running = true;
    }

    function onUpdate() {
        if (verifyProc.running || updateProc.running)
            return;
        busy = root.tr("Updating…");
        busyMode = "update";
        progress = 0;
        progressIndeterminate = true;
        stageText = root.tr("Waiting for authorization…");
        failed = false;
        errorText = "";
        logText = "";
        sawSuccess = false;
        sawUpdateError = false;
        authFailed = false;
        postActionSeconds = 0;
        postUpdateAction = "";
        updateProc.running = true;
    }

    function onReboot() {
        Quickshell.execDetached(["systemctl", "reboot"]);
    }

    function togglePostUpdateAction(action) {
        if (root.busyMode !== "update" && root.postActionSeconds <= 0)
            return;
        if (root.postUpdateAction === action)
            root.postUpdateAction = "";
        else
            root.postUpdateAction = action;
        if (root.postActionSeconds > 0) {
            if (root.postUpdateAction === "") {
                root.postActionSeconds = 0;
            } else {
                root.postActionSeconds = 5;
            }
        }
    }

    function runPostUpdateAction() {
        var action = root.postUpdateAction;
        root.postActionSeconds = 0;
        root.postUpdateAction = "";
        if (action === "reboot")
            Quickshell.execDetached(["systemctl", "reboot"]);
        else if (action === "poweroff")
            Quickshell.execDetached(["systemctl", "poweroff"]);
    }

    function handleUpdateLine(rawLine) {
        var line = String(rawLine || "").trim();
        if (line.length === 0)
            return;

        var rec = null;
        try {
            rec = JSON.parse(line);
        } catch (e) {
            // pkexec/outros comandos podem escrever texto puro; guarda só o essencial.
            if (line.indexOf("Command output") < 0)
                root.appendDetail(line);
            return;
        }
        if (!rec || typeof rec !== "object")
            return;

        var msg = String(rec.msg || "");
        var lvl = String(rec.level || "").toUpperCase();

        // Saída crua de bootc/flatpak (muito ruidosa) não interessa ao painel.
        if (msg === "Command output")
            return;

        if (msg === "Updating" && rec.title) {
            root.progressIndeterminate = false;
            var title = root.moduleLabel(String(rec.title));
            var desc = rec.description ? root.stageLabel(String(rec.description)) : "";
            root.stageText = desc ? title + " · " + desc : title;
            var overall = Number(rec.overall);
            if (!isNaN(overall))
                root.progress = Math.max(0, Math.min(100, overall));
            return;
        }

        if (msg === "Waiting for network connectivity" || msg === "Hardware checks passed") {
            root.stageText = root.stageLabel(msg);
            return;
        }

        if (msg === "Updates Completed Successfully") {
            root.sawSuccess = true;
            root.progress = 100;
            root.stageText = root.tr("Update completed");
            return;
        }

        if (msg === "Updates finished with errors!" || msg === "Exited with failed updates.") {
            root.sawUpdateError = true;
            return;
        }

        if (msg === "An update is already in progress. Please wait for it to complete.") {
            root.errorText = root.tr("An update is already in progress.");
            return;
        }

        if (msg === "Skipping updates, network is metered") {
            root.errorText = root.tr("Metered network: update postponed.");
            return;
        }

        if (lvl === "ERROR" || msg === "module_fail") {
            root.sawUpdateError = true;
            var detail = rec.error !== undefined ? String(rec.error)
                : (rec.output !== undefined ? String(rec.output) : "");
            root.errorText = root.friendlyError(rec, detail);
            if (detail.length > 0)
                root.appendDetail(msg + ": " + detail);
            else
                root.appendDetail(msg);
            return;
        }

        if (lvl === "WARN") {
            var warn = rec.output !== undefined ? String(rec.output)
                : (rec.error !== undefined ? String(rec.error) : msg);
            if (warn.length > 0)
                root.appendDetail(warn);
            return;
        }

        if (lvl === "INFO" && msg.length > 0 && msg !== "Hardware checks passed") {
            // Mantém mensagens úteis (ex.: "System module has completed.") fora do log ruidoso;
            // o próximo "Updating" atualiza a etapa. Só registra avisos de módulo concluído.
            if (msg.indexOf("module has completed") >= 0) {
                var mod = root.moduleLabel(rec.module || "");
                if (mod.length > 0)
                    root.appendDetail(root.tr("%1: completed", mod));
            }
        }
    }

    function handleUpdateStderr(rawLine) {
        var line = String(rawLine || "").trim();
        if (line.length === 0)
            return;
        if (line.toLowerCase().indexOf("request dismissed") >= 0 ||
            line.toLowerCase().indexOf("not authorized") >= 0) {
            root.authFailed = true;
            return;
        }
        // Ruído comum do pkexec/polkit; só guarda em caso de falha real.
        if (line.indexOf("Error executing command") >= 0 || line.indexOf("polkit") >= 0) {
            root.appendDetail(line);
        }
    }

    function handleVerifyFinished(exitCode) {
        busy = "";
        busyMode = "";
        progressIndeterminate = false;
        stageText = "";
        if (exitCode !== 0) {
            failed = true;
            errorText = root.tr("Could not check for updates.");
            var raw = verifyRaw.trim();
            if (raw.length > 0)
                appendDetail(raw);
            else
                appendDetail(root.tr("bootc upgrade --check exited with code %1", exitCode));
            verifyDone = false;
        } else {
            failed = false;
            errorText = "";
            logText = "";
            parseCheckOutput(verifyRaw);
        }
        refresh();
    }

    function handleUpdateFinished(exitCode) {
        busy = "";
        busyMode = "";
        progressIndeterminate = false;
        var updateSucceeded = false;

        if (exitCode === 126 || exitCode === 127 || authFailed) {
            failed = true;
            errorText = root.tr("Authentication cancelled — try again.");
            stageText = "";
        } else if (sawUpdateError || exitCode !== 0) {
            failed = true;
            if (!errorText)
                errorText = root.tr("The update failed (code %1).", exitCode);
            if (!stageText)
                stageText = "";
        } else if (sawSuccess) {
            failed = false;
            errorText = "";
            logText = "";
            stageText = "";
            verifyDone = true;
            updateAvailable = false;
            latestVersion = root.version;
            latestDigest = root.currentDigest;
            latestSize = "";
            updateSucceeded = true;
        } else if (!errorText) {
            failed = false;
            stageText = "";
        }

        if (updateSucceeded && root.postUpdateAction !== "") {
            root.postActionSeconds = 5;
        } else {
            root.postActionSeconds = 0;
            root.postUpdateAction = "";
        }
        refresh();
    }

    Component.onCompleted: refresh()

    Timer {
        id: postActionTimer
        interval: 1000
        repeat: true
        running: root.postActionSeconds > 0
        onTriggered: {
            if (root.postActionSeconds > 1) {
                root.postActionSeconds -= 1;
            } else {
                root.runPostUpdateAction();
            }
        }
    }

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
                    root.currentDigest = image.imageDigest || image.digest || "";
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

        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => { root.verifyRaw += data + "\n"; }
        }
        stderr: SplitParser {
            splitMarker: "\n"
            onRead: data => { root.verifyRaw += data + "\n"; }
        }
        onExited: exitCode => root.handleVerifyFinished(exitCode)
    }

    Process {
        id: updateProc
        // Manual: permite reaplicar a mesma versão e não bloqueia por bateria/CPU/rede.
        command: ["pkexec", "uupd", "--json", "--force", "--hw-check=false"]

        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => root.handleUpdateLine(data)
        }
        stderr: SplitParser {
            splitMarker: "\n"
            onRead: data => root.handleUpdateStderr(data)
        }
        onExited: exitCode => root.handleUpdateFinished(exitCode)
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
                text: root.tr("update")
                font.pixelSize: root.textSize
                color: Theme.widgetActiveTextColor
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }

    verticalBarPill: horizontalBarPill

    component PostActionChip: Rectangle {
        id: chip
        property string action: ""
        property string label: ""
        property string iconName: ""
        readonly property bool selected: root.postUpdateAction === chip.action
        height: 38
        radius: Theme.cornerRadius
        color: chip.selected ? Theme.primary : Theme.withAlpha(Theme.surfaceText, 0.06)
        border.width: chip.selected ? 0 : 1
        border.color: Theme.withAlpha(Theme.surfaceText, 0.14)

        Row {
            anchors.centerIn: parent
            spacing: Theme.spacingXS

            DIcon {
                name: chip.iconName
                size: Theme.fontSizeMedium + 2
                color: chip.selected ? Theme.onPrimary : Theme.surfaceText
            }

            StyledText {
                text: chip.label
                font.pixelSize: Theme.fontSizeSmall
                font.weight: Theme.fontWeightMedium
                color: chip.selected ? Theme.onPrimary : Theme.surfaceText
            }
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.togglePostUpdateAction(chip.action)
        }
    }

    popoutWidth: 400
    popoutHeight: 520

    popoutContent: Component {
        PopoutComponent {
            id: popout
            headerText: root.tr("Updates")
            detailsText: root.tr("uupd handles bootc + flatpak · fwupd only notifies firmware")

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
                                name: root.staged ? "refresh"
                                    : (root.verifyDone ? (root.updateAvailable ? "system_update_alt" : "verified_user") : "info")
                                size: Theme.fontSizeMedium + 2
                                color: (root.staged || (root.verifyDone && root.updateAvailable))
                                    ? Theme.primary : Theme.surfaceVariantText
                            }

                            StyledText {
                                width: parent.width - Theme.fontSizeMedium - Theme.spacingS
                                text: root.checkTitle
                                font.pixelSize: Theme.fontSizeSmall
                                font.weight: Theme.fontWeightMedium
                                color: (root.staged || (root.verifyDone && root.updateAvailable))
                                    ? Theme.primary : Theme.surfaceText
                                wrapMode: Text.WordWrap
                            }
                        }

                        StyledText {
                            width: parent.width
                            text: root.checkDetail
                            font.pixelSize: Theme.fontSizeSmall
                            color: Theme.surfaceVariantText
                            wrapMode: Text.WordWrap
                        }
                    }
                }

                // Estado de trabalho + barra de progresso
                Rectangle {
                    visible: root.busy.length > 0
                    width: parent.width
                    height: busyColumn.implicitHeight + Theme.spacingM * 2
                    radius: Theme.cornerRadius
                    color: root.failed ? Theme.withAlpha(Theme.error, 0.10) : Theme.withAlpha(Theme.primary, 0.10)

                    Column {
                        id: busyColumn
                        anchors.fill: parent
                        anchors.margins: Theme.spacingM
                        spacing: Theme.spacingXS

                        Row {
                            spacing: Theme.spacingXS

                            DIcon {
                                name: root.busyMode === "update" ? "system_update_alt" : "manage_search"
                                size: Theme.fontSizeMedium + 2
                                color: root.failed ? Theme.error : Theme.primary
                            }

                            StyledText {
                                text: root.busyLabel
                                font.pixelSize: Theme.fontSizeSmall
                                font.weight: Theme.fontWeightMedium
                                color: root.failed ? Theme.error : Theme.primary
                            }
                        }

                        DLinearProgress {
                            width: parent.width
                            visible: root.busyMode === "update" || root.busyMode === "verify"
                            value: Math.max(0, Math.min(1, root.progress / 100))
                            indeterminate: root.progressIndeterminate
                            showStopIndicator: false
                            color: root.failed ? Theme.error : Theme.primary
                            trackColor: Theme.withAlpha(root.failed ? Theme.error : Theme.primary, 0.18)
                        }

                        StyledText {
                            visible: root.stageText.length > 0
                            width: parent.width
                            text: root.stageText
                            font.pixelSize: Theme.fontSizeSmall
                            color: Theme.surfaceVariantText
                            wrapMode: Text.WordWrap
                        }
                    }
                }

                // Ações opcionais ao término da atualização (sem seleção = nada)
                Rectangle {
                    visible: root.busyMode === "update" || root.postActionSeconds > 0
                    width: parent.width
                    height: postActionColumn.implicitHeight + Theme.spacingM * 2
                    radius: Theme.cornerRadius
                    color: Theme.withAlpha(Theme.primary, 0.06)

                    Column {
                        id: postActionColumn
                        anchors.fill: parent
                        anchors.margins: Theme.spacingM
                        spacing: Theme.spacingS

                        StyledText {
                            width: parent.width
                            text: root.tr("When the update finishes")
                            font.pixelSize: Theme.fontSizeSmall
                            font.weight: Theme.fontWeightMedium
                            color: Theme.surfaceText
                            wrapMode: Text.WordWrap
                        }

                        Row {
                            width: parent.width
                            spacing: Theme.spacingS

                            PostActionChip {
                                width: (parent.width - parent.spacing) / 2
                                action: "reboot"
                                iconName: "restart_alt"
                                label: root.tr("Reboot")
                            }

                            PostActionChip {
                                width: (parent.width - parent.spacing) / 2
                                action: "poweroff"
                                iconName: "power_settings_new"
                                label: root.tr("Shut down")
                            }
                        }

                        StyledText {
                            visible: root.postActionSeconds > 0
                            width: parent.width
                            text: root.postUpdateAction === "reboot"
                                ? root.tr("Restarting in %1 s…", root.postActionSeconds)
                                : root.tr("Shutting down in %1 s…", root.postActionSeconds)
                            font.pixelSize: Theme.fontSizeSmall
                            font.weight: Theme.fontWeightMedium
                            color: Theme.primary
                            wrapMode: Text.WordWrap
                        }

                        StyledText {
                            visible: root.postActionSeconds > 0
                            width: parent.width
                            text: root.tr("Click the selected option again to cancel.")
                            font.pixelSize: Theme.fontSizeSmall
                            color: Theme.surfaceVariantText
                            wrapMode: Text.WordWrap
                        }
                    }
                }

                // Erro amigável
                Rectangle {
                    visible: root.errorText.length > 0 && root.busy.length === 0
                    width: parent.width
                    height: errorColumn.implicitHeight + Theme.spacingM * 2
                    radius: Theme.cornerRadius
                    color: Theme.withAlpha(Theme.error, 0.10)

                    Column {
                        id: errorColumn
                        anchors.fill: parent
                        anchors.margins: Theme.spacingM
                        spacing: Theme.spacingXS

                        Row {
                            width: parent.width
                            spacing: Theme.spacingS

                            DIcon {
                                name: "error_outline"
                                size: Theme.fontSizeMedium + 2
                                color: Theme.error
                            }

                            StyledText {
                                width: parent.width - Theme.fontSizeMedium - Theme.spacingS
                                text: root.errorText
                                font.pixelSize: Theme.fontSizeSmall
                                color: Theme.error
                                wrapMode: Text.WordWrap
                            }
                        }
                    }
                }

                // Log/detalhes do último comando (erros e resultado do Verificar)
                Rectangle {
                    visible: root.logText.length > 0
                    width: parent.width
                    height: Math.min(logText.implicitHeight + Theme.spacingM * 2, 150)
                    radius: Theme.cornerRadius
                    color: Theme.withAlpha(Theme.surfaceText, 0.05)

                    StyledText {
                        id: logText
                        anchors.fill: parent
                        anchors.margins: Theme.spacingM
                        text: root.logText
                        font.pixelSize: Theme.fontSizeSmall
                        font.family: Theme.monoFontFamily
                        color: root.failed ? Theme.error : Theme.surfaceVariantText
                        wrapMode: Text.WrapAnywhere
                        elide: Text.ElideRight
                    }
                }

                DButton {
                    maximumWidth: parent.width
                    width: parent.width
                    text: root.busy.length > 0 ? root.tr("Updating…")
                        : (root.verifyDone && !root.updateAvailable ? root.tr("Update anyway")
                            : (root.staged ? root.tr("Update again") : root.tr("Update now")))
                    iconName: "download"
                    enabled: root.busy.length === 0 && root.postActionSeconds === 0
                    onClicked: root.onUpdate()
                }

                Row {
                    width: parent.width
                    spacing: Theme.spacingS

                    DButton {
                        width: (parent.width - parent.spacing) / 2
                        text: root.tr("Verify")
                        iconName: "search"
                        variant: "tonal"
                        enabled: root.busy.length === 0 && root.postActionSeconds === 0
                        onClicked: root.onVerify()
                    }

                    DButton {
                        width: (parent.width - parent.spacing) / 2
                        text: root.tr("Reboot")
                        iconName: "restart_alt"
                        variant: "tonal"
                        enabled: root.staged && root.busy.length === 0 && root.postActionSeconds === 0
                        onClicked: root.onReboot()
                    }
                }
            }
        }
    }
}
