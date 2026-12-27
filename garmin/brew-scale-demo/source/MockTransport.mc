import Toybox.Lang;
import Toybox.Timer;

//! A pretend scale for the simulator: water pours at 4 g/s while its timer runs.
//! Like the real one, it will not start again after a stop until it is reset.
(:mock)
class MockTransport extends BookooScale.ScaleTransport {
    private const TICK_MS = 100;
    private var _timer as Timer.Timer?;
    private var _step as Symbol?;
    private var _subscribed as Boolean = false;
    private var _running as Boolean = false;
    private var _milliseconds as Number = 0;
    private var _centigrams as Number = 1850;

    function initialize() {
        BookooScale.ScaleTransport.initialize();
    }

    function open() as Boolean {
        return next(:opened);
    }

    function startScan() as Boolean {
        return next(:found);
    }

    function connect() as Boolean {
        return next(:linked);
    }

    function subscribe() as BookooScale.ScaleError {
        next(:subscribed);
        return BookooScale.ERROR_NONE;
    }

    function write(bytes as ByteArray) as Boolean {
        if (bytes[2] == 0x01) {
            _centigrams = 0;
        } else if (bytes[2] == 0x04) {
            _running = _running || _milliseconds == 0;
        } else {
            _running = false;
            if (bytes[2] == 0x06) {
                _milliseconds = 0;
            }
        }
        return next(:written);
    }

    function close() as Void {
        var timer = _timer;
        _timer = null;
        _step = null;
        _subscribed = false;
        if (timer != null) {
            timer.stop();
        }
    }

    //! Answer on the next tick, as a real radio would answer later.
    private function next(step as Symbol) as Boolean {
        _step = step;
        if (_timer == null) {
            var timer = new Timer.Timer();
            timer.start(method(:onTick), TICK_MS, true);
            _timer = timer;
        }
        return true;
    }

    function onTick() as Void {
        var c = client();
        if (c == null) {
            close();
            return;
        }
        var step = _step;
        _step = null;
        if (step == :opened) {
            c.onOpened(true);
        } else if (step == :found) {
            c.onScaleFound();
        } else if (step == :linked) {
            c.onLinkChanged(true);
        } else if (step == :subscribed) {
            _subscribed = true;
            c.onSubscribed(true);
        } else if (step == :written) {
            c.onWritten(true);
        }
        if (_subscribed) {
            if (_running) {
                _milliseconds += TICK_MS;
                _centigrams += 40;
            }
            c.onPacket(packet());
        }
    }

    private function packet() as ByteArray {
        var flow = _running ? 400 : 0;
        var bytes = [
            0x03, 0x0B,
            (_milliseconds >> 16) & 0xFF, (_milliseconds >> 8) & 0xFF, _milliseconds & 0xFF,
            0x00,
            0x00, (_centigrams >> 16) & 0xFF, (_centigrams >> 8) & 0xFF, _centigrams & 0xFF,
            0x00, (flow >> 8) & 0xFF, flow & 0xFF,
            80, 0x00, 0x0A, 0x01, 0x00, 0x00, 0x00
        ]b;
        bytes[19] = BookooScale.xorOf(bytes, 19);
        return bytes;
    }
}
