import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

//! START: connect, then start and stop the timer. UP: tare, or hold it to save
//! the bean weight. DOWN: reset the timer. BACK leaves the app.
//!
//! Listens for real buttons, not Garmin's "behaviors": on a touchscreen those
//! also come from taps and swipes, so a wet finger could tare mid-pour.
class BrewDelegate extends WatchUi.InputDelegate {
    private const BACK_TWICE_MS = 2000;

    private var _model as BrewModel;
    private var _backIsButton as Boolean = false;
    private var _lastSwipeBack as Number?;

    function initialize(model as BrewModel) {
        InputDelegate.initialize();
        _model = model;
    }

    function onKey(keyEvent as WatchUi.KeyEvent) as Boolean {
        var key = keyEvent.getKey();
        if (key == WatchUi.KEY_ENTER) {
            if (_model.isReady()) {
                _model.toggleTimer();
            } else {
                _model.toggleConnection();
            }
        } else if (key == WatchUi.KEY_UP) {
            _model.tare();
        } else if (key == WatchUi.KEY_MENU) { // holding UP
            _model.saveBeans();
        } else if (key == WatchUi.KEY_DOWN) {
            _model.resetTimer();
        } else if (key == WatchUi.KEY_ESC) {
            return !shouldLeave();
        } else {
            return false;
        }
        return true;
    }

    function onKeyPressed(keyEvent as WatchUi.KeyEvent) as Boolean {
        if (keyEvent.getKey() == WatchUi.KEY_ESC) {
            _backIsButton = true;
        }
        return false;
    }

    //! A swipe right also arrives as BACK, but without onKeyPressed first. Two
    //! in a row still leave, in case a watch doesn't report the press.
    private function shouldLeave() as Boolean {
        if (_backIsButton) {
            _backIsButton = false;
            return true;
        }
        var now = System.getTimer();
        var last = _lastSwipeBack;
        _lastSwipeBack = now;
        return last != null && now - last < BACK_TWICE_MS;
    }

    // Swallow the other touches.

    function onTap(clickEvent as WatchUi.ClickEvent) as Boolean {
        return true;
    }

    function onHold(clickEvent as WatchUi.ClickEvent) as Boolean {
        return true;
    }

    function onSwipe(swipeEvent as WatchUi.SwipeEvent) as Boolean {
        return true;
    }
}
