import QtQuick

// Rolagem inercial padronizada para Flickable/ListView/GridView do Bit Cubo Shell.
// Intercepta a rodinha e o scroll de touchpad e conduz contentX/contentY com uma
// mola criticamente amortecida (resposta suave + cauda de inércia), mantendo o
// mesmo toque em todos os painéis. Também uniformiza os parâmetros de flick por
// arrasto do Flickable subjacente.
WheelHandler {
    id: root

    property Flickable flickable: null
    property bool scrollHorizontal: false
    property bool scrollVertical: true
    // Pixels lógicos por "notch" de 120 unidades de angleDelta.
    property real wheelStep: 72
    // Em listas aninhadas, deixa o evento seguir para o Flickable pai ao atingir
    // o topo/fim (ou quando a lista não tem overflow).
    property bool propagateAtBounds: true
    // Frequência natural da mola (rad/s): maior = resposta mais rápida,
    // menor = cauda de inércia mais longa.
    property real responsiveness: 18

    signal scrollStarted()

    acceptedDevices: PointerDevice.Mouse | PointerDevice.Touchpad
    blocking: false

    property real _target: 0
    property real _velocity: 0
    property bool _animating: false
    property bool _writing: false
    property real _lastTick: 0

    property Timer animTimer: Timer {
        interval: 16
        repeat: true
        running: false
        onTriggered: root._tick()
    }

    Component.onCompleted: root._configure()
    onFlickableChanged: root._configure()

    property Connections flickConnections: Connections {
        target: root.flickable

        function onMovingChanged() {
            if (root.flickable && root.flickable.moving && root._animating)
                root._stop();
        }
        function onContentHeightChanged() {
            if (!root._animating)
                root._target = root._pos();
        }
        function onContentWidthChanged() {
            if (!root._animating)
                root._target = root._pos();
        }
    }

    function _configure() {
        if (!root.flickable)
            return;
        // Mesmo amortecimento para arrasto/flick nativo em todos os painéis.
        root.flickable.flickDeceleration = 1200;
        root.flickable.maximumFlickVelocity = 3200;
    }

    function _isHorizontal() {
        return root.scrollHorizontal && !root.scrollVertical;
    }

    function _maxPos() {
        var f = root.flickable;
        if (!f)
            return 0;
        if (root._isHorizontal())
            return Math.max(0, f.contentWidth - f.width);
        return Math.max(0, f.contentHeight - f.height);
    }

    function _pos() {
        var f = root.flickable;
        if (!f)
            return 0;
        return root._isHorizontal() ? f.contentX : f.contentY;
    }

    function _setPos(v) {
        var f = root.flickable;
        if (!f)
            return;
        root._writing = true;
        if (root._isHorizontal())
            f.contentX = v;
        else
            f.contentY = v;
        root._writing = false;
    }

    function _clamp(v, maxPos) {
        var m = maxPos !== undefined ? maxPos : root._maxPos();
        return Math.max(0, Math.min(m, v));
    }

    function _stop() {
        root._animating = false;
        root.animTimer.stop();
        root._velocity = 0;
        root._lastTick = 0;
    }

    function _start() {
        if (!root._animating) {
            root._animating = true;
            root._lastTick = 0;
            root.scrollStarted();
        }
        if (!root.animTimer.running)
            root.animTimer.start();
    }

    function _wheelDelta(event) {
        var pdx = event.pixelDelta ? event.pixelDelta.x : 0;
        var pdy = event.pixelDelta ? event.pixelDelta.y : 0;
        var adx = event.angleDelta ? event.angleDelta.x : 0;
        var ady = event.angleDelta ? event.angleDelta.y : 0;
        var hasPixel = Math.abs(pdx) > 0.001 || Math.abs(pdy) > 0.001;
        if (root._isHorizontal()) {
            // Rodinha vertical sobre abas/pin também rola na horizontal.
            if (hasPixel)
                return -(Math.abs(pdy) >= Math.abs(pdx) ? pdy : pdx);
            var ang = ady !== 0 ? ady : adx;
            return -ang * (root.wheelStep / 120.0);
        }
        if (hasPixel && Math.abs(pdy) > 0.001)
            return -pdy;
        return -ady * (root.wheelStep / 120.0);
    }

    onWheel: function(event) {
        var f = root.flickable;
        if (!f) {
            event.accepted = false;
            return;
        }
        var maxPos = root._maxPos();
        if (maxPos <= 0.5) {
            event.accepted = false;
            return;
        }
        var delta = root._wheelDelta(event);
        if (Math.abs(delta) < 0.01) {
            event.accepted = false;
            return;
        }
        var cur = root._pos();
        if (!root._animating) {
            root._target = cur;
            root._velocity = 0;
        }
        var next = root._clamp(root._target + delta, maxPos);
        if (root.propagateAtBounds && Math.abs(next - root._target) < 0.01) {
            var atStart = delta < 0 && root._target <= 0.5;
            var atEnd = delta > 0 && root._target >= maxPos - 0.5;
            if (atStart || atEnd) {
                event.accepted = false;
                return;
            }
        }
        root._target = next;
        root._start();
        event.accepted = true;
    }

    function _tick() {
        var f = root.flickable;
        if (!f) {
            root._stop();
            return;
        }
        var now = Date.now();
        var dt = root._lastTick > 0
            ? Math.max(0.004, Math.min(0.05, (now - root._lastTick) / 1000.0))
            : 0.016;
        root._lastTick = now;

        var maxPos = root._maxPos();
        root._target = root._clamp(root._target, maxPos);
        var cur = root._pos();
        var omega = Math.max(4, root.responsiveness);
        var disp = root._target - cur;
        var accel = omega * omega * disp - 2 * omega * root._velocity;
        root._velocity += accel * dt;
        var next = cur + root._velocity * dt;
        if (next <= 0) {
            next = 0;
            root._velocity = 0;
        } else if (next >= maxPos) {
            next = maxPos;
            root._velocity = 0;
        }
        root._setPos(next);

        if (Math.abs(root._target - next) < 0.25 && Math.abs(root._velocity) < 2.0) {
            root._setPos(root._target);
            root._stop();
        }
    }
}
