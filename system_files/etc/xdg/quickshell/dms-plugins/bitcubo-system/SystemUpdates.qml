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
            return "Atualização pronta para aplicar";
        if (root.verifyDone)
            return root.updateAvailable ? "Nova versão disponível" : "Você já está na versão mais nova";
        return "Atualizações do sistema";
    }

    readonly property string checkDetail: {
        if (root.staged)
            return "Nova imagem: " + root.stagedVersion + " · reinicie para entrar nela";
        if (root.verifyDone) {
            if (root.updateAvailable) {
                var detail = "Disponível: " + root.latestVersion;
                if (root.latestSize.length > 0)
                    detail += " · " + root.latestSize;
                detail += " · versão instalada: " + root.version;
                return detail;
            }
            return "Versão instalada: " + root.version + " · você pode usar Atualizar mesmo assim para reaplicar/atualizar pacotes.";
        }
        return "Use Verificar para consultar a versão mais nova no servidor.";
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
            return "Sistema";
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
            "Downloading": "baixando imagem",
            "Importing": "importando camadas",
            "Deploying": "aplicando deploy",
            "Loading": "carregando",
            "System Apps": "apps do sistema",
            "Firmware Update Notification": "verificando firmware",
            "Waiting for network connectivity": "aguardando rede",
            "Hardware checks passed": "verificando hardware"
        };
        if (map[s])
            return map[s];
        if (s.indexOf("Apps for User:") === 0)
            return "apps do usuário " + s.slice("Apps for User:".length).trim();
        return s;
    }

    function friendlyError(rec, detail) {
        var msg = String((rec && rec.msg) || "");
        var all = (msg + " " + String(detail || "")).toLowerCase();
        if (all.indexOf("failed to init config") >= 0 || all.indexOf("invalid keys") >= 0)
            return "Configuração do uupd inválida — veja os detalhes abaixo.";
        if (all.indexOf("hardware checks failed") >= 0)
            return "Atualização adiada pelas verificações de hardware (bateria/CPU/rede).";
        if (all.indexOf("metered") >= 0)
            return "Rede limitada (metered): atualização adiada.";
        if (all.indexOf("already in progress") >= 0)
            return "Já existe uma atualização em andamento.";
        if (all.indexOf("dismissed") >= 0 || all.indexOf("not authorized") >= 0)
            return "Autenticação cancelada — tente novamente.";
        if (msg === "module_fail") {
            var m = String((rec && rec.module) || "").trim();
            var c = String((rec && rec.context) || "").trim();
            var where = [m, c].filter(function(x) { return x.length > 0; }).join(" · ");
            return "Falha na atualização" + (where ? " (" + where + ")." : ".");
        }
        if (msg.length > 0)
            return "Falha na atualização: " + msg;
        return "Falha na atualização.";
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
        busy = "Verificando…";
        busyMode = "verify";
        progress = 0;
        progressIndeterminate = true;
        stageText = "Consultando a versão mais nova no servidor…";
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
        busy = "Atualizando…";
        busyMode = "update";
        progress = 0;
        progressIndeterminate = true;
        stageText = "Aguardando autorização…";
        failed = false;
        errorText = "";
        logText = "";
        sawSuccess = false;
        sawUpdateError = false;
        authFailed = false;
        updateProc.running = true;
    }

    function onReboot() {
        Quickshell.execDetached(["systemctl", "reboot"]);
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
            root.stageText = "Atualização concluída";
            return;
        }

        if (msg === "Updates finished with errors!" || msg === "Exited with failed updates.") {
            root.sawUpdateError = true;
            return;
        }

        if (msg === "An update is already in progress. Please wait for it to complete.") {
            root.errorText = "Já existe uma atualização em andamento.";
            return;
        }

        if (msg === "Skipping updates, network is metered") {
            root.errorText = "Rede limitada (metered): atualização adiada.";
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
                    root.appendDetail(mod + ": concluído");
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
            errorText = "Não foi possível verificar as atualizações.";
            var raw = verifyRaw.trim();
            if (raw.length > 0)
                appendDetail(raw);
            else
                appendDetail("bootc upgrade --check saiu com código " + exitCode);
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

        if (exitCode === 126 || exitCode === 127 || authFailed) {
            failed = true;
            errorText = "Autenticação cancelada — tente novamente.";
            stageText = "";
        } else if (sawUpdateError || exitCode !== 0) {
            failed = true;
            if (!errorText)
                errorText = "A atualização falhou (código " + exitCode + ").";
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
        } else if (!errorText) {
            failed = false;
            stageText = "";
        }
        refresh();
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
                text: "update"
                font.pixelSize: root.textSize
                color: Theme.widgetActiveTextColor
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }

    verticalBarPill: horizontalBarPill

    popoutWidth: 400
    popoutHeight: 520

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
                    text: root.busy.length > 0 ? "Atualizando…"
                        : (root.verifyDone && !root.updateAvailable ? "Atualizar mesmo assim"
                            : (root.staged ? "Atualizar novamente" : "Atualizar agora"))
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
