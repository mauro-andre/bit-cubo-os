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

    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
    // IMPORTANTE: com blocking true o WheelHandler marca o ponto como aceito
    // antes de emitir `wheel`, então o Flickable não recebe o mesmo evento e não
    // roda a rolagem nativa em paralelo (que brigava com a mola e causava saltos
    // e velocidade dupla). A propagação para Flickables ancestrais é feita aqui,
    // mexendo diretamente em contentX/contentY com a mesma mola.
    blocking: true

    property real _target: 0
    property real _velocity: 0
    property bool _animating: false
    property bool _writing: false
    property real _lastTick: 0
    // Flickables ancestrais rolados por tabela quando esta lista chega ao limite.
    property var _forwards: []

    property Timer animTimer: Timer {
        interval: 16
        repeat: true
        running: false
        onTriggered: root._tick()
    }

    Component.onCompleted: {
        root._configure();
        root._retarget();
    }
    onFlickableChanged: {
        root._stopAll();
        root._configure();
        root._retarget();
    }

    property Connections flickConnections: Connections {
        target: root.flickable

        function onMovingChanged() {
            if (root.flickable && root.flickable.moving && root._animating)
                root._stopAll();
        }
        function onContentHeightChanged() {
            root._retarget();
        }
        function onContentWidthChanged() {
            root._retarget();
        }
        function onContentYChanged() {
            root._externalMove();
        }
        function onContentXChanged() {
            root._externalMove();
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

    function _maxFor(f, horizontal) {
        if (!f)
            return 0;
        if (horizontal)
            return Math.max(0, f.contentWidth - f.width);
        return Math.max(0, f.contentHeight - f.height);
    }

    function _maxPos() {
        return root._maxFor(root.flickable, root._isHorizontal());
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

    function _clampFor(v, maxPos) {
        return Math.max(0, Math.min(maxPos, v));
    }

    function _retarget() {
        if (!root.flickable)
            return;
        if (!root._animating)
            root._target = root._pos();
        else
            root._target = root._clamp(root._target, root._maxPos());
    }

    function _externalMove() {
        if (root._writing)
            return;
        if (root._animating) {
            root._animating = false;
            root._velocity = 0;
            root._maybeStopTimer();
        }
    }

    function _maybeStopTimer() {
        if (!root._animating && root._forwards.length === 0) {
            root.animTimer.stop();
            root._lastTick = 0;
        }
    }

    function _startTimer() {
        if (!root.animTimer.running) {
            root._lastTick = 0;
            root.animTimer.start();
        }
    }

    function _stopAll() {
        root._animating = false;
        root._velocity = 0;
        root._forwards = [];
        root.animTimer.stop();
        root._lastTick = 0;
    }

    function _wheelDelta(event) {
        var pdx = event.pixelDelta ? event.pixelDelta.x : 0;
        var pdy = event.pixelDelta ? event.pixelDelta.y : 0;
        var adx = event.angleDelta ? event.angleDelta.x : 0;
        var ady = event.angleDelta ? event.angleDelta.y : 0;
        var hasPixel = Math.abs(pdx) > 0.001 || Math.abs(pdy) > 0.001;
        var hasAngle = Math.abs(adx) > 0.001 || Math.abs(ady) > 0.001;
        var phase = event.phase !== undefined ? event.phase : Qt.NoScrollPhase;
        // Entalhe de roda "clicável" chega sem fase de scroll, com angleDelta
        // de ±120 e às vezes também um pixelDelta sintético pequeno (ex.: 15).
        // Nesse caso usamos angleDelta (wheelStep px por entalhe). Já o scroll
        // contínuo de touchpad chega com fase de scroll e pixelDelta em pixels
        // reais, que deve ser aplicado direto.
        var usePixel = hasPixel && (phase !== Qt.NoScrollPhase || !hasAngle);
        if (root._isHorizontal()) {
            // Rodinha vertical sobre abas também rola na horizontal.
            if (usePixel)
                return -(Math.abs(pdy) >= Math.abs(pdx) ? pdy : pdx);
            var ang = ady !== 0 ? ady : adx;
            if (Math.abs(ang) < 0.001)
                return 0;
            return -ang * (root.wheelStep / 120.0);
        }
        if (usePixel && Math.abs(pdy) > 0.001)
            return -pdy;
        if (Math.abs(ady) < 0.001)
            return hasPixel && Math.abs(pdy) > 0.001 ? -pdy : 0;
        return -ady * (root.wheelStep / 120.0);
    }

    function _forwardStateFor(flick, horizontal) {
        for (var i = 0; i < root._forwards.length; i++) {
            var st = root._forwards[i];
            if (st.flickable === flick) {
                st.horizontal = horizontal;
                return st;
            }
        }
        var pos = horizontal ? flick.contentX : flick.contentY;
        var created = { "flickable": flick, "horizontal": horizontal, "target": pos, "velocity": 0 };
        root._forwards.push(created);
        return created;
    }

    function _forwardToAncestor(delta) {
        var horizontal = root._isHorizontal();
        var cur = root.flickable ? root.flickable.parent : null;
        var guard = 0;
        while (cur && guard < 32) {
            guard++;
            var isFlick = cur.contentX !== undefined && cur.contentY !== undefined
                && cur.contentWidth !== undefined && cur.contentHeight !== undefined;
            if (isFlick && cur !== root.flickable) {
                var maxPos = root._maxFor(cur, horizontal);
                if (maxPos > 0.5) {
                    var st = root._forwardStateFor(cur, horizontal);
                    var next = root._clampFor(st.target + delta, maxPos);
                    var residual = delta - (next - st.target);
                    st.target = next;
                    var curPos = horizontal ? cur.contentX : cur.contentY;
                    if (Math.abs(st.target - curPos) > 0.01 || Math.abs(st.velocity) > 0.01)
                        root._startTimer();
                    if (!root.propagateAtBounds || Math.abs(residual) < 0.01)
                        return;
                    delta = residual;
                }
            }
            cur = cur.parent ? cur.parent : null;
        }
    }

    function _scrollBy(delta) {
        var maxPos = root._maxPos();
        if (maxPos <= 0.5) {
            if (root.propagateAtBounds)
                root._forwardToAncestor(delta);
            return;
        }
        var cur = root._pos();
        if (!root._animating) {
            root._target = cur;
            root._velocity = 0;
        }
        var next = root._clamp(root._target + delta, maxPos);
        var residual = delta - (next - root._target);
        root._target = next;
        if (Math.abs(root._target - cur) > 0.01 || root._animating) {
            if (!root._animating) {
                root._animating = true;
                root.scrollStarted();
            }
            root._startTimer();
        }
        if (root.propagateAtBounds && Math.abs(residual) > 0.01)
            root._forwardToAncestor(residual);
    }

    onWheel: function(event) {
        if (!root.flickable)
            return;
        var delta = root._wheelDelta(event);
        if (Math.abs(delta) < 0.01)
            return;
        root._scrollBy(delta);
    }

    function _tick() {
        var now = Date.now();
        var dt = root._lastTick > 0
            ? Math.max(0.004, Math.min(0.05, (now - root._lastTick) / 1000.0))
            : 0.016;
        root._lastTick = now;
        var omega = Math.max(4, root.responsiveness);

        if (root._animating && root.flickable) {
            var maxPos = root._maxPos();
            root._target = root._clamp(root._target, maxPos);
            var cur = root._pos();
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
                root._animating = false;
                root._velocity = 0;
            }
        }

        for (var i = root._forwards.length - 1; i >= 0; i--) {
            var st = root._forwards[i];
            var flick = st ? st.flickable : null;
            if (!flick) {
                root._forwards.splice(i, 1);
                continue;
            }
            var horiz = st.horizontal === true;
            var maxP = root._maxFor(flick, horiz);
            st.target = root._clampFor(st.target, maxP);
            var p = horiz ? flick.contentX : flick.contentY;
            var d = st.target - p;
            var a = omega * omega * d - 2 * omega * st.velocity;
            st.velocity += a * dt;
            var nxt = p + st.velocity * dt;
            if (nxt <= 0) {
                nxt = 0;
                st.velocity = 0;
            } else if (nxt >= maxP) {
                nxt = maxP;
                st.velocity = 0;
            }
            if (horiz)
                flick.contentX = nxt;
            else
                flick.contentY = nxt;
            if (Math.abs(st.target - nxt) < 0.25 && Math.abs(st.velocity) < 2.0) {
                if (horiz)
                    flick.contentX = st.target;
                else
                    flick.contentY = st.target;
                root._forwards.splice(i, 1);
            }
        }

        if (!root._animating && root._forwards.length === 0) {
            root.animTimer.stop();
            root._lastTick = 0;
        }
    }
}
