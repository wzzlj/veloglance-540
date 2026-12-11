// [INPUT]: 依赖 Toybox.Application/Lang/WatchUi 与 VeloGlanceView 的生命周期委托方法
// [OUTPUT]: 导出 VeloGlanceApp 入口类，负责创建视图、响应配置变更与退出时刷盘检查点
// [POS]: Connect IQ DataField 应用入口，衔接系统生命周期与 VeloGlanceView
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

class VeloGlanceApp extends Application.AppBase {
    private var _view as VeloGlanceView? = null;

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

    function onStop(state as Dictionary?) as Void {
        if (_view != null) {
            (_view as VeloGlanceView).onAppStop();
        }
    }
}
