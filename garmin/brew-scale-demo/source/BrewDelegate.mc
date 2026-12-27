import Toybox.Lang;
import Toybox.WatchUi;

//! START: connect, then start and stop the timer. UP: tare, or hold it to
//! save the bean weight. DOWN: reset the
//! timer. BACK leaves the app.
class BrewDelegate extends WatchUi.BehaviorDelegate {
    private var _model as BrewModel;

    function initialize(model as BrewModel) {
        BehaviorDelegate.initialize();
        _model = model;
    }

    function onSelect() as Boolean {
        if (_model.isReady()) {
            _model.toggleTimer();
        } else {
            _model.toggleConnection();
        }
        return true;
    }

    function onPreviousPage() as Boolean {
        _model.tare();
        return true;
    }

    //! Holding UP on a Fenix 6.
    function onMenu() as Boolean {
        _model.saveBeans();
        return true;
    }

    function onNextPage() as Boolean {
        _model.resetTimer();
        return true;
    }
}
