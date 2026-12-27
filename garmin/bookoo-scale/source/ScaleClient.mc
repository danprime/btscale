import Toybox.Lang;
import Toybox.Timer;

module BookooScale {

    const REGISTER_TIMEOUT_MS = 3000;
    const SCAN_TIMEOUT_MS = 30000;
    const CONNECT_TIMEOUT_MS = 15000;
    const RECONNECT_TIMEOUT_MS = 30000;
    const SUBSCRIBE_TIMEOUT_MS = 10000;
    const COMMAND_TIMEOUT_MS = 5000;

    //! Finds a BOOKOO scale, keeps the link up, reports weight and sends commands.
    //! Uses one of the app's few timers: for the current connection step, or for
    //! the command in flight, which never overlap.
    class ScaleClient {
        private var _listener as WeakReference;
        private var _transport as ScaleTransport;
        private var _state as ScaleState = STATE_IDLE;
        private var _pending as ScaleCommand?;
        private var _timer as Timer.Timer?;

        //! transport: null for real Bluetooth.
        function initialize(listener as ScaleListener, transport as ScaleTransport?) {
            _listener = listener.weak();
            _transport = transport != null ? transport : new BleTransport();
            _transport.setClient(self);
        }

        function getState() as ScaleState {
            return _state;
        }

        //! More about the last Bluetooth problem, or null. For troubleshooting,
        //! not for users.
        function getFailureDetail() as String? {
            return _transport.getFailureDetail();
        }

        //! Start looking for a scale. Does nothing unless idle.
        function connect() as Void {
            if (_state != STATE_IDLE) {
                return;
            }
            enter(STATE_REGISTERING, ERROR_NONE, REGISTER_TIMEOUT_MS);
            if (_state == STATE_REGISTERING && !_transport.open()) {
                giveUp(ERROR_BLUETOOTH_UNAVAILABLE);
            }
        }

        //! Drop the link or stop looking. Call this from your app's onStop().
        function disconnect() as Void {
            if (_state != STATE_IDLE) {
                giveUp(ERROR_NONE);
            }
        }

        function tare() as CommandResult {
            return send(COMMAND_TARE);
        }

        function startTimer() as CommandResult {
            return send(COMMAND_START);
        }

        function stopTimer() as CommandResult {
            return send(COMMAND_STOP);
        }

        //! Back to 0:00. A stopped scale ignores startTimer() until this is sent.
        function resetTimer() as CommandResult {
            return send(COMMAND_RESET);
        }

        //! RESULT_PENDING means onCommandResult will follow. Any other result is
        //! final: nothing was sent.
        function send(command as ScaleCommand) as CommandResult {
            if (_state != STATE_READY) {
                return RESULT_NOT_CONNECTED;
            }
            if (_pending != null) {
                return RESULT_BUSY;
            }
            _pending = command;
            startDeadline(COMMAND_TIMEOUT_MS);
            if (!_transport.write(commandBytes(command))) {
                _pending = null;
                stopDeadline();
                return RESULT_FAILED;
            }
            return RESULT_PENDING;
        }

        // Called by the transport.

        function onOpened(ok as Boolean) as Void {
            if (_state != STATE_REGISTERING) {
                return;
            }
            if (ok) {
                scan(ERROR_NONE);
            } else {
                giveUp(ERROR_BLUETOOTH_UNAVAILABLE);
            }
        }

        function onScanFailed() as Void {
            if (_state == STATE_SCANNING) {
                giveUp(ERROR_SCAN_FAILED);
            }
        }

        function onScaleFound() as Void {
            if (_state != STATE_SCANNING) {
                return;
            }
            enter(STATE_CONNECTING, ERROR_NONE, CONNECT_TIMEOUT_MS);
            if (_state == STATE_CONNECTING && !_transport.connect()) {
                giveUp(ERROR_CONNECT_FAILED);
            }
        }

        function onLinkChanged(connected as Boolean) as Void {
            if (connected && _state == STATE_CONNECTING) {
                enter(STATE_SUBSCRIBING, ERROR_NONE, SUBSCRIBE_TIMEOUT_MS);
                if (_state != STATE_SUBSCRIBING) {
                    return;
                }
                var error = _transport.subscribe();
                if (error != ERROR_NONE) {
                    giveUp(error);
                }
            } else if (!connected && (_state == STATE_SUBSCRIBING || _state == STATE_READY)) {
                // The watch keeps trying a paired device by itself, so just wait.
                enter(STATE_CONNECTING, ERROR_DISCONNECTED, RECONNECT_TIMEOUT_MS);
            }
        }

        function onSubscribed(ok as Boolean) as Void {
            if (_state != STATE_SUBSCRIBING) {
                return;
            }
            if (ok) {
                enter(STATE_READY, ERROR_NONE, 0);
            } else {
                giveUp(ERROR_SUBSCRIBE_FAILED);
            }
        }

        function onPacket(bytes as ByteArray) as Void {
            if (_state != STATE_READY) {
                return;
            }
            var reading = parseWeight(bytes);
            var target = listener();
            if (reading != null && target != null) {
                target.onWeight(reading);
            }
        }

        function onWritten(ok as Boolean) as Void {
            if (_pending != null) {
                stopDeadline();
                finishCommand(ok ? RESULT_OK : RESULT_FAILED);
            }
        }

        //! The current step or command ran out of time. Public for the timer.
        function onDeadline() as Void {
            stopDeadline();
            if (_state == STATE_REGISTERING) {
                // No answer is not a refusal. Garmin's own sample never waits for
                // one; if it did fail, the service will be missing later.
                scan(ERROR_NONE);
            } else if (_state == STATE_SCANNING) {
                giveUp(ERROR_SCALE_NOT_FOUND);
            } else if (_state == STATE_CONNECTING) {
                giveUp(ERROR_CONNECT_TIMEOUT);
            } else if (_state == STATE_SUBSCRIBING) {
                giveUp(ERROR_SUBSCRIBE_FAILED);
            } else if (_state == STATE_READY && _pending != null) {
                // Bluetooth allows no new request until the old one is answered,
                // so a silent scale needs a fresh link.
                finishCommand(RESULT_TIMED_OUT);
                if (_state == STATE_READY) {
                    _transport.close();
                    scan(ERROR_LINK_RESET);
                }
            }
        }

        private function scan(reason as ScaleError) as Void {
            enter(STATE_SCANNING, reason, SCAN_TIMEOUT_MS);
            if (_state == STATE_SCANNING && !_transport.startScan()) {
                giveUp(ERROR_SCAN_FAILED);
            }
        }

        private function giveUp(error as ScaleError) as Void {
            _transport.close();
            enter(STATE_IDLE, error, 0);
        }

        //! The listener may call back into the client from here, so callers check
        //! _state before carrying on.
        private function enter(state as ScaleState, error as ScaleError, timeoutMs as Number) as Void {
            _state = state;
            if (timeoutMs > 0) {
                startDeadline(timeoutMs);
            } else {
                stopDeadline();
            }
            if (_pending != null) {
                finishCommand(RESULT_DISCONNECTED);
                if (_state != state) {
                    return;
                }
            }
            var target = listener();
            if (target != null) {
                target.onStateChanged(state, error);
            }
        }

        private function finishCommand(result as CommandResult) as Void {
            var command = _pending;
            _pending = null;
            var target = listener();
            if (command != null && target != null) {
                target.onCommandResult(command, result);
            }
        }

        private function listener() as ScaleListener? {
            return _listener.stillAlive() ? _listener.get() as ScaleListener? : null;
        }

        private function startDeadline(ms as Number) as Void {
            stopDeadline();
            var timer = new Timer.Timer();
            timer.start(method(:onDeadline), ms, false);
            _timer = timer;
        }

        //! Lets go of the timer too: its callback refers back to this object.
        private function stopDeadline() as Void {
            var timer = _timer;
            _timer = null;
            if (timer != null) {
                timer.stop();
            }
        }
    }
}
