import QtQuick
import Quickshell

// Rolagem inercial padronizada para Flickable/ListView/GridView do Bit Cubo Shell.
//
// - Touchpad (eventos com fase de scroll + pixelDelta): movimento direto com o
//   mesmo ganho e momentum do DMS (touchpadSpeed 3.5, momentum 0.92/0.15) e,
//   ao soltar os dedos, um fling que desacelera com atrito 0.96 até parar.
// - Rodinha/high-res wheel: alvo animado por mola criticamente amortecida
//   (resposta suave + cauda de inércia, wheelStep px por entalhe de 120).
// - Também uniformiza flickDeceleration/maximumFlickVelocity para arrasto.
WheelHandler {
    id: root

    property Flickable flickable: null
    property bool scrollHorizontal: false
    property bool scrollVertical: true
    // Pixels lógicos por "notch" de 120 unidades de angleDelta (roda clicável).
    property real wheelStep: 60
    // Em listas aninhadas, deixa o evento seguir para o Flickable pai ao atingir
    // o topo/fim (ou quando a lista não tem overflow).
    property bool propagateAtBounds: true
    // Frequência natural da mola (rad/s): maior = resposta mais rápida,
    // menor = cauda de inércia mais longa.
    property real responsiveness: 18

    // Parâmetros de inércia do touchpad (mesmos valores do DMS).
    property real touchpadSpeed: 3.5
    property real momentumRetention: 0.92
    property real momentumDeltaFactor: 0.15
    property real maxMomentumVelocity: 2500
    property real minMomentumVelocity: 50
    property real momentumStopThreshold: 5
    property real velocitySampleWindowMs: 100
    property real momentumTimeThreshold: 50
    property real friction: 0.96
    property real flickDeceleration: 1500
    property real maximumFlickVelocity: 2000

    signal scrollStarted()

    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
    // Com blocking true o WheelHandler marca o ponto como aceito antes de emitir
    // `wheel`, impedindo o Flickable de processar a mesma roda em paralelo.
    // A propagação para Flickables ancestrais é feita aqui, com a mesma mola.
    blocking: true

    property real _target: 0
    property real _velocity: 0
    property bool _animating: false
    property bool _momentumActive: false
    property real _momentumVelocity: 0
    property real _momentum: 0
    property real _lastWheelTime: 0
    property var _velocitySamples: []
    property bool _sessionUsedMouseWheel: false
    property bool _touchGestureActive: false
    property bool _writing: false
    property real _lastTick: 0
    // Última posição escrita por nós (para distinguir ajustes de pixel do Qt).
    property real _lastWritten: 0
    // Flickables ancestrais rolados por tabela quando esta lista chega ao limite.
    property var _forwards: []
    readonly property bool _debug: (Quickshell.env("BITCUBO_KINETIC_DEBUG") || "") === "1"

    property Timer animTimer: Timer {
        interval: 16
        repeat: true
        running: false
        onTriggered: root._tick()
    }

    // Fim do gesto de touchpad caso o compositor/Qt não entregue ScrollEnd.
    property Timer settleTimer: Timer {
        interval: 80
        repeat: false
        running: false
        onTriggered: root._finishGesture(true)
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
    onActiveChanged: {
        if (!root.active)
            root._finishGesture(true);
    }

    property Connections flickConnections: Connections {
        target: root.flickable

        function onMovingChanged() {
            if (root.flickable && root.flickable.moving
                    && (root._animating || root._momentumActive || root._forwards.length > 0))
                root._stopAll();
        }
        function onContentHeightChanged() {
            root._retarget();
        }
        function onContentWidthChanged() {
            root._retarget();
        }
        function onContentYChanged() {
            if (!root._isHorizontal())
                root._externalMove();
        }
        function onContentXChanged() {
            if (root._isHorizontal())
                root._externalMove();
        }
    }

    function _configure() {
        if (!root.flickable)
            return;
        root.flickable.flickDeceleration = root.flickDeceleration;
        root.flickable.maximumFlickVelocity = root.maximumFlickVelocity;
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
        root._lastWritten = v;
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
        if (!root._animating && !root._momentumActive)
            root._target = root._pos();
        else if (root._animating)
            root._target = root._clamp(root._target, root._maxPos());
    }

    function _externalMove() {
        if (root._writing)
            return;
        if (root._animating || root._momentumActive) {
            var cur = root._pos();
            // O Flickable do Qt faz fixup/snap para pixel inteiro no fim do
            // evento de roda (ScrollEnd), alterando < 1px a posição logo
            // depois de o fling começar. Isso não pode cancelar a inércia:
            // só mudanças externas de verdade (ex.: positionViewAtIndex,
            // teclado, outro gesto) devem interromper.
            if (Math.abs(cur - root._lastWritten) <= 1.5) {
                root._lastWritten = cur;
                return;
            }
            root._animating = false;
            root._velocity = 0;
            root._momentumActive = false;
            root._momentumVelocity = 0;
            root._target = root._pos();
            root._maybeStopTimer();
        }
    }

    function _maybeStopTimer() {
        if (!root._animating && !root._momentumActive && root._forwards.length === 0) {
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
        root._momentumActive = false;
        root._momentumVelocity = 0;
        root._momentum = 0;
        root._lastWheelTime = 0;
        root._velocitySamples = [];
        root._sessionUsedMouseWheel = false;
        root._touchGestureActive = false;
        root.settleTimer.stop();
        root._forwards = [];
        root._target = root._pos();
        root._lastWritten = root._target;
        root.animTimer.stop();
        root._lastTick = 0;
    }

    function _isTouchpadEvent(event) {
        var phase = event.phase;
        // No Qt 6.12/Wayland a fase de scroll existe só para touchpad
        // (axis_source=finger). Roda de mouse também recebe pixelDelta
        // (15px por entalhe de 120), portanto phase == NoScrollPhase é
        // rodinha/high-res wheel e usa a mola (wheelStep), não o touchpad.
        if (phase !== undefined)
            return phase !== Qt.NoScrollPhase;
        // Fallback para Qt sem phase no WheelEvent: pixelDelta com ângulo que
        // não é múltiplo de entalhe (120) indica scroll contínuo.
        var pdx = event.pixelDelta ? event.pixelDelta.x : 0;
        var pdy = event.pixelDelta ? event.pixelDelta.y : 0;
        var ady = event.angleDelta ? event.angleDelta.y : 0;
        var hasPixel = Math.abs(pdx) > 0.001 || Math.abs(pdy) > 0.001;
        return hasPixel && Math.abs(ady % 120) > 0.001;
    }

    function _rawDelta(event, usePixel) {
        var pdx = event.pixelDelta ? event.pixelDelta.x : 0;
        var pdy = event.pixelDelta ? event.pixelDelta.y : 0;
        var adx = event.angleDelta ? event.angleDelta.x : 0;
        var ady = event.angleDelta ? event.angleDelta.y : 0;
        if (usePixel) {
            if (root._isHorizontal()) {
                // Gesto vertical sobre a faixa de abas também rola na horizontal.
                if (Math.abs(pdx) > 0.001 || Math.abs(pdy) > 0.001)
                    return Math.abs(pdy) >= Math.abs(pdx) ? -pdy : -pdx;
                var fangH = Math.abs(ady) >= Math.abs(adx) ? ady : adx;
                return -fangH / 12.0;
            }
            if (Math.abs(pdy) > 0.001)
                return -pdy;
            // pixelDelta pode arredondar para zero em frames lentos do touchpad;
            // no Wayland o angleDelta contínuo equivale a ~12x o pixelDelta.
            if (Math.abs(ady) > 0.001)
                return -ady / 12.0;
            return 0;
        }
        if (root._isHorizontal()) {
            var ang = ady !== 0 ? ady : adx;
            if (Math.abs(ang) < 0.001)
                return 0;
            return -ang * (root.wheelStep / 120.0);
        }
        if (Math.abs(ady) < 0.001) {
            // Fallback raro: pixelDelta sem fase de scroll.
            if (Math.abs(pdy) > 0.001)
                return -pdy * root.touchpadSpeed;
            return 0;
        }
        return -ady * (root.wheelStep / 120.0);
    }

    function _flingVelocity(now) {
        var cutoff = now - root.velocitySampleWindowMs;
        var first = 0;
        while (first < root._velocitySamples.length
               && root._velocitySamples[first].time <= cutoff) {
            first++;
        }
        if (root._velocitySamples.length - first < 2)
            return 0;
        var span = now - root._velocitySamples[first].time;
        if (span <= 0)
            return 0;
        var distance = 0;
        for (var i = first; i < root._velocitySamples.length; i++)
            distance += root._velocitySamples[i].delta;
        var velocity = distance / span * 1000.0;
        return Math.max(-root.maxMomentumVelocity,
                        Math.min(root.maxMomentumVelocity, velocity));
    }

    function _finishGesture(fromTimeout) {
        root.settleTimer.stop();
        if (root._sessionUsedMouseWheel) {
            root._velocitySamples = [];
            root._momentum = 0;
            root._momentumVelocity = 0;
            root._touchGestureActive = false;
            return;
        }
        if (!root._touchGestureActive)
            return;
        root._touchGestureActive = false;
        // Em timeout sem ScrollEnd, a soltura aconteceu junto do último evento
        // recebido: usar a janela de amostras relativa a ele (senão as amostras
        // já teriam expirado dos 100 ms e a velocidade daria zero).
        var refNow = Date.now();
        if (fromTimeout && root._lastWheelTime > 0)
            refNow = Math.min(refNow, root._lastWheelTime + 16);
        var velocity = root._flingVelocity(refNow);
        if (root._debug)
            console.warn("kinetic finish velocity=" + velocity.toFixed(1) + " timeout=" + fromTimeout);
        root._velocitySamples = [];
        root._momentum = 0;
        root._lastWheelTime = 0;
        if (Math.abs(velocity) >= root.minMomentumVelocity) {
            root._momentumVelocity = velocity;
            root._momentumActive = true;
            root._animating = false;
            root._velocity = 0;
            root._startTimer();
        } else {
            root._momentumVelocity = 0;
            root._momentumActive = false;
            root._maybeStopTimer();
        }
    }

    function _handleTouchpad(delta, phased) {
        root._sessionUsedMouseWheel = false;
        root._touchGestureActive = true;
        // Com fase, o fim do gesto chega em ScrollEnd (e em activeChanged):
        // o settleTimer só é fallback para eventos sem fase. Assim pausar os
        // dedos sem soltar não dispara um fling antes da hora.
        if (phased)
            root.settleTimer.stop();
        else
            root.settleTimer.restart();
        if (root._momentumActive) {
            root._momentumActive = false;
            root._momentumVelocity = 0;
        }
        if (root._animating) {
            root._animating = false;
            root._velocity = 0;
        }
        var now = Date.now();
        var timeDelta = now - root._lastWheelTime;
        root._lastWheelTime = now;

        var scaled = delta * root.touchpadSpeed;
        root._velocitySamples.push({ "delta": scaled, "time": now });
        var cutoff = now - root.velocitySampleWindowMs;
        var kept = [];
        for (var i = 0; i < root._velocitySamples.length; i++) {
            var sample = root._velocitySamples[i];
            if (sample.time > cutoff)
                kept.push(sample);
        }
        root._velocitySamples = kept;

        if (timeDelta < root.momentumTimeThreshold) {
            root._momentum = root._momentum * root.momentumRetention
                + scaled * root.momentumDeltaFactor;
            scaled += root._momentum;
        } else {
            root._momentum = 0;
        }

        root._scrollImmediate(scaled);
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

    function _scrollImmediate(delta) {
        var maxPos = root._maxPos();
        if (maxPos <= 0.5) {
            root._target = root._pos();
            if (root.propagateAtBounds)
                root._forwardToAncestor(delta);
            return;
        }
        var cur = root._pos();
        var next = root._clamp(cur + delta, maxPos);
        var residual = delta - (next - cur);
        root._target = next;
        if (Math.abs(next - cur) > 0.001) {
            root._setPos(next);
            root.scrollStarted();
        }
        if (root.propagateAtBounds && Math.abs(residual) > 0.01)
            root._forwardToAncestor(residual);
    }

    function _scrollBy(delta) {
        if (root._momentumActive) {
            root._momentumActive = false;
            root._momentumVelocity = 0;
        }
        root._momentum = 0;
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
        if (event.phase !== undefined && event.phase === Qt.ScrollEnd) {
            root._finishGesture(false);
            return;
        }
        var touchpad = root._isTouchpadEvent(event);
        var delta = root._rawDelta(event, touchpad);
        if (Math.abs(delta) < 0.001)
            return;
        if (root._debug) {
            console.warn("kinetic wheel kind=" + (touchpad ? "touchpad" : "wheel")
                + " delta=" + delta.toFixed(2)
                + " phase=" + String(event.phase)
                + " pixel=" + (event.pixelDelta ? event.pixelDelta.x + "," + event.pixelDelta.y : "?")
                + " angle=" + (event.angleDelta ? event.angleDelta.x + "," + event.angleDelta.y : "?"));
        }
        var hasPhase = event.phase !== undefined && event.phase !== Qt.NoScrollPhase;
        if (touchpad) {
            root._handleTouchpad(delta, hasPhase);
        } else {
            root.settleTimer.stop();
            root._touchGestureActive = false;
            root._sessionUsedMouseWheel = true;
            root._velocitySamples = [];
            root._lastWheelTime = Date.now();
            root._scrollBy(delta);
        }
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

        if (root._momentumActive && root.flickable) {
            var momMax = root._maxPos();
            var momCur = root._pos();
            var momNext = momCur + root._momentumVelocity * dt;
            if (momNext <= 0) {
                root._setPos(0);
                root._target = 0;
                root._momentumActive = false;
                root._momentumVelocity = 0;
            } else if (momNext >= momMax) {
                root._setPos(momMax);
                root._target = momMax;
                root._momentumActive = false;
                root._momentumVelocity = 0;
            } else {
                root._setPos(momNext);
                root._target = momNext;
                root._momentumVelocity *= Math.pow(root.friction, dt / 0.016);
                if (Math.abs(root._momentumVelocity) < root.momentumStopThreshold) {
                    root._momentumActive = false;
                    root._momentumVelocity = 0;
                }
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

        if (!root._animating && !root._momentumActive && root._forwards.length === 0) {
            root.animTimer.stop();
            root._lastTick = 0;
        }
    }
}
