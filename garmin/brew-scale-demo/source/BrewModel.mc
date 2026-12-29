import Toybox.Application.Storage;
import Toybox.Lang;
import Toybox.WatchUi;

//! Lighter than this is an empty scale, not beans.
const MIN_BEAN_GRAMS = 1.0f;

//! A shorter run is a slip of the finger, and doesn't replace the previous brew.
const MIN_BREW_MS = 10000;

const PREVIOUS_BREW_KEY = "previousBrew";

function formatTime(milliseconds as Number) as String {
    var seconds = milliseconds / 1000;
    return (seconds / 60).toString() + ":" + (seconds % 60).format("%02d");
}

//! What the screen shows, kept up to date by the scale.
class BrewModel extends BookooScale.ScaleListener {
    var reading as BookooScale.WeightReading?;
    var status as String = "";
    var statusIsProblem as Boolean = false;
    var beanGrams as Float?;
    var timerRunning as Boolean = false;
    //! Like "3:05 286g". Kept when the app closes.
    var previousBrew as String?;
    private var _client as BookooScale.ScaleClient;

    function initialize() {
        BookooScale.ScaleListener.initialize();
        _client = new BookooScale.ScaleClient(self, createTransport());
        var saved = Storage.getValue(PREVIOUS_BREW_KEY);
        if (saved instanceof String) {
            previousBrew = saved;
        }
    }

    function isReady() as Boolean {
        return _client.getState() == BookooScale.STATE_READY;
    }

    function isIdle() as Boolean {
        return _client.getState() == BookooScale.STATE_IDLE;
    }

    //! A technical note to report when connecting failed.
    function problemDetail() as String? {
        return isIdle() ? _client.getFailureDetail() : null;
    }

    function toggleConnection() as Void {
        if (isIdle()) {
            _client.connect();
        } else {
            _client.disconnect();
        }
    }

    function close() as Void {
        _client.disconnect();
    }

    function tare() as Void {
        report(_client.tare());
    }

    //! Remember what is on the scale now as the bean weight.
    function saveBeans() as Void {
        var last = reading;
        if (last == null) {
            return;
        }
        if (last.grams < MIN_BEAN_GRAMS) {
            setStatus("Weigh beans first", true);
        } else {
            beanGrams = last.grams;
            setStatus("Beans " + last.grams.format("%.1f") + " g", false);
        }
    }

    //! Water per gram of beans, or null without beans or water.
    function ratio() as Float? {
        var beans = beanGrams;
        var last = reading;
        if (beans == null || last == null || last.grams <= 0) {
            return null;
        }
        return last.grams / beans;
    }

    private function setStatus(text as String, isProblem as Boolean) as Void {
        status = text;
        statusIsProblem = isProblem;
        WatchUi.requestUpdate();
    }

    function resetTimer() as Void {
        report(_client.resetTimer());
    }

    //! Stopped part-way: the scale wants a reset before it will start again.
    function needsReset() as Boolean {
        var last = reading;
        return last != null && !timerRunning && last.milliseconds > 0;
    }

    function toggleTimer() as Void {
        report(timerRunning ? _client.stopTimer() : _client.startTimer());
    }

    function onStateChanged(state as BookooScale.ScaleState, error as BookooScale.ScaleError) as Void {
        if (state != BookooScale.STATE_READY) {
            reading = null;
            timerRunning = false;
        }
        setStatus(describe(state, error), false);
    }

    function onWeight(next as BookooScale.WeightReading) as Void {
        // The scale's clock moving means its timer runs, even if it was started
        // on the scale itself.
        var last = reading;
        if (timerRunning && last != null && next.milliseconds == last.milliseconds) {
            saveBrew(next);
        }
        timerRunning = last != null && next.milliseconds > last.milliseconds;
        reading = next;
        WatchUi.requestUpdate();
    }

    //! Called as the timer stops, before the brewer is lifted off.
    private function saveBrew(end as BookooScale.WeightReading) as Void {
        if (end.milliseconds < MIN_BREW_MS) {
            return;
        }
        var brew = formatTime(end.milliseconds) + " " + end.grams.format("%.0f") + "g";
        previousBrew = brew;
        Storage.setValue(PREVIOUS_BREW_KEY, brew);
    }

    function onCommandResult(command as BookooScale.ScaleCommand, result as BookooScale.CommandResult) as Void {
        report(result);
    }

    private function report(result as BookooScale.CommandResult) as Void {
        if (result == BookooScale.RESULT_OK || result == BookooScale.RESULT_PENDING) {
            setStatus("", false);
        } else if (result == BookooScale.RESULT_BUSY) {
            setStatus("Busy, try again", true);
        } else {
            setStatus("Command failed", true);
        }
    }

    private function describe(state as BookooScale.ScaleState, error as BookooScale.ScaleError) as String {
        if (state == BookooScale.STATE_READY) {
            return "";
        }
        if (state != BookooScale.STATE_IDLE) {
            if (error == BookooScale.ERROR_DISCONNECTED || error == BookooScale.ERROR_LINK_RESET) {
                return "Reconnecting";
            }
            return state == BookooScale.STATE_CONNECTING || state == BookooScale.STATE_SUBSCRIBING
                ? "Connecting" : "Searching";
        }
        if (error == BookooScale.ERROR_NONE) {
            return "Not connected";
        }
        if (error == BookooScale.ERROR_BLUETOOTH_UNAVAILABLE) {
            return "No Bluetooth";
        }
        if (error == BookooScale.ERROR_SCAN_FAILED) {
            return "Scan failed";
        }
        if (error == BookooScale.ERROR_SERVICE_MISSING) {
            return "Not a BOOKOO";
        }
        if (error == BookooScale.ERROR_SUBSCRIBE_FAILED) {
            return "No weight data";
        }
        if (error == BookooScale.ERROR_SCALE_NOT_FOUND) {
            return "No scale found";
        }
        return "Connection failed";
    }
}
