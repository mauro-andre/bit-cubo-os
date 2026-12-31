pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../bitcubo-ui"

// Atualizações do sistema (bitcuboSystem nativo):
// - status da imagem bootc (instalada + staged) via pkexec bootc status --json;
// - verificação via pkexec bootc upgrade --check;
// - aplicação via `systemctl start uupd-manual.service` (regra polkit do uupd),
//   com progresso lido dos registros JSON no journal do systemd;
// - ações pós-atualização (reiniciar/desligar) com contagem de 5 s cancelável.
QtObject {
    id: root

    property string installedVersion: "?"
    property string currentDigest: ""
    property bool staged: false
    property string stagedVersion: ""

    property bool checking: false
    property bool checked: false
    property bool updateAvailable: false
    property string latestVersion: ""
    property string latestDigest: ""
    property string latestSize: ""
    property string verifyRaw: ""

    property bool applying: false
    property bool updateSucceeded: false
    property real progress: 0
    property bool progressIndeterminate: false
    property string stageText: ""
    property bool failed: false
    property string errorText: ""
    property string logText: ""

    property bool sawSuccess: false
    property bool sawUpdateError: false
    property bool authFailed: false
    property int updateStartedAt: 0
    property string updateStderr: ""

    property string postUpdateAction: ""
    property int postActionSeconds: 0

    readonly property bool readyToApply: root.staged || root.updateSucceeded
    readonly property string busyLabel: {
        if (!root.applying)
            return "";
        var pct = !root.progressIndeterminate ? " · " + Math.round(root.progress) + "%" : "";
        return root.stageText + pct;
    }

    function appendDetail(text) {
        var line = String(text || "").trim();
        if (line.length === 0)
            return;
        var s = root.logText ? root.logText + "\n" + line : line;
        if (s.length > 1400)
            s = "…" + s.slice(s.length - 1400);
        root.logText = s;
    }

    function moduleLabel(title) {
        var s = String(title || "").toLowerCase();
        if (s === "system")
            return I18n.tr("updates.moduleSystem");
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
            "Bootc": "updates.stageBootc",
            "Downloading": "updates.stageDownloading",
            "Importing": "updates.stageImporting",
            "Deploying": "updates.stageDeploying",
            "Loading": "updates.stageLoading",
            "System Apps": "updates.stageSystemApps",
            "Firmware Update Notification": "updates.stageFirmware",
            "Waiting for network connectivity": "updates.stageNetwork",
            "Hardware checks passed": "updates.stageHardware"
        };
        if (s.indexOf("Apps for User:") === 0)
            return I18n.tr("updates.stageUserApps", s.slice("Apps for User:".length).trim());
        if (map[s])
            return I18n.tr(map[s]);
        return s;
    }

    function friendlyError(rec, detail) {
        var msg = String((rec && rec.msg) || "");
        var all = (msg + " " + String(detail || "")).toLowerCase();
        if (all.indexOf("failed to init config") >= 0 || all.indexOf("invalid keys") >= 0)
            return I18n.tr("updates.invalidConfig");
        if (all.indexOf("hardware checks failed") >= 0)
            return I18n.tr("updates.hwChecks");
        if (all.indexOf("metered") >= 0)
            return I18n.tr("updates.metered");
        if (all.indexOf("already in progress") >= 0)
            return I18n.tr("updates.inProgress");
        if (all.indexOf("dismissed") >= 0 || all.indexOf("not authorized") >= 0)
            return I18n.tr("updates.authCancelled");
        if (msg === "module_fail") {
            var mod = String((rec && rec.module) || "").trim();
            var ctx = String((rec && rec.context) || "").trim();
            var where = [mod, ctx].filter(function(x) { return x.length > 0; }).join(" · ");
            return where.length > 0 ? I18n.tr("updates.failedModule", where) : I18n.tr("updates.failed");
        }
        if (msg.length > 0)
            return I18n.tr("updates.failedWith", msg);
        return I18n.tr("updates.failed");
    }

    function refreshStatus() {
        if (!root.statusProc.running)
            root.statusProc.running = true;
    }

    function applyBootcStatus(raw) {
        try {
            var doc = JSON.parse(String(raw || "{}"));
            var st = (doc && doc.status) || ({});
            var booted = st.booted || ({});
            var image = booted.image || ({});
            root.installedVersion = String(image.version || image.imageDigest || image.digest || "?");
            root.currentDigest = String(image.imageDigest || image.digest || "");
            var stagedImg = (st.staged && st.staged.image) ? st.staged.image : null;
            root.staged = stagedImg !== null;
            root.stagedVersion = stagedImg
                ? String(stagedImg.version || stagedImg.imageDigest || stagedImg.digest || "?")
                : "";
        } catch (e) {
            console.warn("bitcubo-updates: bootc status inválido:", e);
        }
    }

    function checkForUpdates() {
        if (root.checking || root.applying || root.verifyProc.running)
            return;
        root.checking = true;
        root.checked = false;
        root.failed = false;
        root.errorText = "";
        root.logText = "";
        root.verifyRaw = "";
        root.updateAvailable = false;
        root.latestVersion = "";
        root.latestDigest = "";
        root.latestSize = "";
        root.verifyProc.running = true;
    }

    function finishVerify(exitCode) {
        root.checking = false;
        root.checked = true;
        var raw = String(root.verifyRaw || "");
        if (exitCode === 0) {
            var mver = raw.match(/Version:\s*([^\s]+)/);
            var mdig = raw.match(/Digest:\s*([^\s]+)/);
            var msize = raw.match(/Total new layers:[^\n]*?Size:\s*([^\n]+)/);
            if (mver && mver[1].length > 0) {
                root.latestVersion = mver[1];
                root.latestDigest = mdig ? mdig[1] : "";
                root.latestSize = msize ? msize[1].replace(/\s+/g, " ").trim() : "";
                root.updateAvailable = (root.latestVersion !== root.installedVersion);
            } else {
                root.latestVersion = root.installedVersion;
                root.latestDigest = root.currentDigest;
                root.latestSize = "";
                root.updateAvailable = false;
            }
            root.failed = false;
            root.errorText = "";
            root.logText = "";
        } else {
            root.failed = true;
            root.errorText = I18n.tr("updates.error");
            var lines = raw.split(/\r?\n/);
            for (var i = 0; i < lines.length; i++) {
                var line = String(lines[i] || "").trim();
                if (line.length > 0) {
                    root.appendDetail(line.replace(/^error:\s*/i, ""));
                    break;
                }
            }
        }
        root.refreshStatus();
    }

    function startUpdate() {
        if (root.applying || root.checking || root.updateProc.running)
            return;
        root.applying = true;
        root.progress = 0;
        root.progressIndeterminate = true;
        root.stageText = I18n.tr("updates.starting");
        root.failed = false;
        root.errorText = "";
        root.logText = "";
        root.sawSuccess = false;
        root.sawUpdateError = false;
        root.authFailed = false;
        root.updateStderr = "";
        root.updateStartedAt = Math.floor(Date.now() / 1000) - 1;
        root.updateSucceeded = false;
        root.checked = false;
        root.postUpdateAction = "";
        root.postActionSeconds = 0;
        if (root.journalProc.running)
            root.updateStartTimer.restart();
        else
            root.journalProc.running = true;
    }

    function handleUpdateLine(rawLine) {
        var line = String(rawLine || "").trim();
        if (line.length === 0)
            return;
        var rec = null;
        try {
            rec = JSON.parse(line);
        } catch (e) {
            return; // ruído do systemd/journal; só interessam registros JSON do uupd
        }
        if (!rec || typeof rec !== "object")
            return;
        var msg = String(rec.msg || "");
        var lvl = String(rec.level || "").toUpperCase();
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
            root.stageText = I18n.tr("updates.completed");
            return;
        }
        if (msg === "Updates finished with errors!" || msg === "Exited with failed updates.") {
            root.sawUpdateError = true;
            return;
        }
        if (msg === "An update is already in progress. Please wait for it to complete.") {
            root.errorText = I18n.tr("updates.inProgress");
            root.sawUpdateError = true;
            return;
        }
        if (msg === "Skipping updates, network is metered") {
            root.errorText = I18n.tr("updates.metered");
            root.sawUpdateError = true;
            return;
        }
        if (lvl === "ERROR" || msg === "module_fail") {
            root.sawUpdateError = true;
            var detail = rec.error !== undefined ? String(rec.error)
                : (rec.output !== undefined ? String(rec.output) : "");
            if (root.errorText.length === 0)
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
        if (lvl === "INFO" && msg.indexOf("module has completed") >= 0) {
            var mod = root.moduleLabel(rec.module || "");
            if (mod.length > 0)
                root.appendDetail(I18n.tr("updates.completedModule", mod));
        }
    }

    function handleFallbackLine(rawLine) {
        var line = String(rawLine || "").trim();
        if (line.length === 0)
            return;
        var rec = null;
        try {
            rec = JSON.parse(line);
        } catch (e) {
            return;
        }
        if (!rec || typeof rec !== "object")
            return;
        var lvl = String(rec.level || "").toUpperCase();
        var msg = String(rec.msg || "");
        if (lvl === "ERROR" || msg === "module_fail" || msg.indexOf("failed") >= 0) {
            if (root.errorText.length === 0) {
                var detail = rec.error !== undefined ? String(rec.error)
                    : (rec.output !== undefined ? String(rec.output) : "");
                root.errorText = root.friendlyError(rec, detail);
            }
            if (rec.error !== undefined)
                root.appendDetail(msg + ": " + String(rec.error));
            else if (msg.length > 0)
                root.appendDetail(msg);
        }
    }

    function finishUpdateFailure(exitCode) {
        root.failed = true;
        if (root.errorText.length === 0)
            root.errorText = I18n.tr("updates.failedCode", exitCode);
        if (root.logText.length === 0 && root.updateStderr.trim().length > 0)
            root.appendDetail(root.updateStderr.trim());
        root.stageText = "";
        root.refreshStatus();
    }

    function handleUpdateFinished(exitCode) {
        root.journalProc.running = false;
        root.updateStartTimer.stop();
        root.applying = false;
        root.progressIndeterminate = false;
        if (exitCode === 126 || exitCode === 127 || root.authFailed) {
            root.failed = true;
            root.errorText = I18n.tr("updates.authCancelled");
            root.stageText = "";
            root.refreshStatus();
            return;
        }
        if (root.sawUpdateError || exitCode !== 0) {
            root.failed = true;
            root.stageText = "";
            if (root.errorText.length === 0 && !root.fallbackProc.running) {
                root.fallbackProc.running = true;
                return;
            }
            root.finishUpdateFailure(exitCode);
            return;
        }
        root.failed = false;
        root.errorText = "";
        root.logText = "";
        root.progress = 100;
        root.stageText = I18n.tr("updates.completed");
        root.checked = true;
        root.updateAvailable = false;
        root.latestVersion = root.installedVersion;
        root.latestDigest = root.currentDigest;
        root.latestSize = "";
        root.updateSucceeded = true;
        root.refreshStatus();
    }

    function choosePostAction(action) {
        if (!(root.updateSucceeded || root.staged))
            return;
        if (action !== "reboot" && action !== "poweroff")
            return;
        root.postUpdateAction = action;
        root.postActionSeconds = 5;
    }

    function cancelPostAction() {
        root.postActionSeconds = 0;
        root.postUpdateAction = "";
    }

    function executePostAction() {
        var action = root.postUpdateAction;
        root.postActionSeconds = 0;
        root.postUpdateAction = "";
        if (action.length === 0)
            return;
        Quickshell.execDetached([
            Quickshell.env("BITCUBO_SHELL_CLI") || "bitcubo-shell",
            "session", action
        ]);
    }

    property Timer autoTimer: Timer {
        interval: 300000
        running: true
        repeat: true
        onTriggered: root.refreshStatus()
    }

    property Timer updateStartTimer: Timer {
        id: updateStartTimer
        interval: 220
        repeat: false
        onTriggered: {
            if (root.applying && !root.updateProc.running)
                root.updateProc.running = true;
        }
    }

    property Timer postActionTimer: Timer {
        interval: 1000
        repeat: true
        running: root.postActionSeconds > 0
        onTriggered: {
            if (root.postActionSeconds > 1) {
                root.postActionSeconds -= 1;
            } else {
                root.executePostAction();
            }
        }
    }

    property Process statusProc: Process {
        id: statusProc
        command: ["pkexec", "bootc", "status", "--json"]
        stdout: StdioCollector {
            onStreamFinished: root.applyBootcStatus(text)
        }
    }

    property Process verifyProc: Process {
        id: verifyProc
        command: ["pkexec", "bootc", "upgrade", "--check"]
        stdout: SplitParser {
            onRead: function(line) {
                root.verifyRaw += String(line) + "\n";
            }
        }
        stderr: SplitParser {
            onRead: function(line) {
                root.verifyRaw += String(line) + "\n";
            }
        }
        onExited: function(exitCode) {
            root.finishVerify(exitCode);
        }
    }

    property Process journalProc: Process {
        id: journalProc
        command: ["journalctl", "-u", "uupd-manual.service", "-f", "-n", "0", "-o", "cat"]
        stdout: SplitParser {
            onRead: function(line) {
                root.handleUpdateLine(line);
            }
        }
        onStarted: {
            if (root.applying)
                root.updateStartTimer.restart();
        }
    }

    property Process fallbackProc: Process {
        id: fallbackProc
        command: [
            "journalctl", "-u", "uupd-manual.service",
            "--since", "@" + String(root.updateStartedAt), "-o", "cat"
        ]
        stdout: SplitParser {
            onRead: function(line) {
                root.handleFallbackLine(line);
            }
        }
        onExited: function(exitCode) {
            if (root.failed && root.errorText.length === 0)
                root.errorText = I18n.tr("updates.failedCode", root.lastUpdateExit);
            if (root.logText.length === 0 && root.updateStderr.trim().length > 0)
                root.appendDetail(root.updateStderr.trim());
            root.stageText = "";
            root.refreshStatus();
        }
    }

    property int lastUpdateExit: 1

    property Process updateProc: Process {
        id: updateProc
        command: [
            "sh", "-c",
            "systemctl reset-failed uupd-manual.service >/dev/null 2>&1 || true; exec systemctl start uupd-manual.service"
        ]
        stderr: SplitParser {
            onRead: function(line) {
                var s = String(line || "").trim();
                if (s.length === 0)
                    return;
                if (s.toLowerCase().indexOf("request dismissed") >= 0
                    || s.toLowerCase().indexOf("not authorized") >= 0
                    || s.toLowerCase().indexOf("interactive authentication") >= 0) {
                    root.authFailed = true;
                }
                if (s.toLowerCase().indexOf("job for ") < 0 && s.toLowerCase().indexOf("see ") !== 0)
                    root.updateStderr += (root.updateStderr.length > 0 ? "\n" : "") + s;
            }
        }
        onExited: function(exitCode) {
            root.lastUpdateExit = exitCode;
            root.handleUpdateFinished(exitCode);
        }
    }

    Component.onCompleted: root.refreshStatus()
}
