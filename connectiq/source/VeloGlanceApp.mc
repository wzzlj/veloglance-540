import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

class VeloGlanceApp extends Application.AppBase {
    private var _view as VeloGlanceView?;

    function initialize() {
        AppBase.initialize();
    }

    function getInitialView() as [Views] or [Views, InputDelegates] {
        _view = new VeloGlanceView();
        return [_view as Views];
    }

    function onSettingsChanged() as Void {
        if (_view != null) {
            (_view as VeloGlanceView).reloadSettings();
        }
        WatchUi.requestUpdate();
    }
}
