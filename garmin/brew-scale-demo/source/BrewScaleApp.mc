import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

class BrewScaleApp extends Application.AppBase {
    private var _model as BrewModel?;

    function initialize() {
        AppBase.initialize();
    }

    function getInitialView() as [WatchUi.Views] or [WatchUi.Views, WatchUi.InputDelegates] {
        var model = new BrewModel();
        _model = model;
        model.toggleConnection();
        return [new BrewView(model), new BrewDelegate(model)];
    }

    function onStop(state as Dictionary?) as Void {
        var model = _model;
        if (model != null) {
            model.close();
        }
    }
}

(:real)
function createTransport() as BookooScale.ScaleTransport? {
    return null;
}

(:mock)
function createTransport() as BookooScale.ScaleTransport? {
    return new MockTransport();
}
