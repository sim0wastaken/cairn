import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

(:background, :glance)
class CairnApp extends Application.AppBase {
    function initialize() {
        AppBase.initialize();
    }

    // These three callbacks are dispatched only in the matching Garmin execution context.
    (:appGlance, :typecheck(disableBackgroundCheck))
    function getGlanceView() as [WatchUi.GlanceView] or [WatchUi.GlanceView, WatchUi.GlanceViewDelegate] or Null {
        return [new CairnGlance()];
    }

    (:typecheck(disableGlanceCheck))
    function getServiceDelegate() as [Toybox.System.ServiceDelegate] {
        return [new AlertService()];
    }

    (:typecheck(false))
    function getInitialView() as [Views] or [Views, InputDelegates] {
        return foreground();
    }
}

function foreground() as [WatchUi.Views, WatchUi.InputDelegates] {
    var face = new Face();
    return [face, new Controls(face)];
}

class Controls extends WatchUi.InputDelegate {
    private var _face as Face;

    function initialize(face as Face) {
        InputDelegate.initialize();
        _face = face;
    }

    function onKey(event as KeyEvent) as Boolean {
        switch (event.getKey()) {
            case WatchUi.KEY_ENTER: _face.select(); break;
            case WatchUi.KEY_ESC: return _face.back();
            case WatchUi.KEY_DOWN: _face.move(1); break;
            case WatchUi.KEY_UP: _face.move(-1); break;
            default: return false;
        }
        return true;
    }

    function onTap(event as ClickEvent) as Boolean {
        var pos = event.getCoordinates();
        var v = _face.bounds;
        if (v.contains(pos[0],pos[1])) { _face.tap(v.localX(pos[0]),v.localY(pos[1])); }
        return true;
    }

    function onHold(event as ClickEvent) as Boolean {
        var pos = event.getCoordinates();
        var v = _face.bounds;
        return v.contains(pos[0],pos[1]) && _face.hold(v.localX(pos[0]),v.localY(pos[1]));
    }

    function onSwipe(event as SwipeEvent) as Boolean {
        switch (event.getDirection()) {
            case WatchUi.SWIPE_LEFT: return _face.swipeLeft();
            case WatchUi.SWIPE_RIGHT: return _face.swipeBack();
            case WatchUi.SWIPE_UP: _face.move(1); break;
            case WatchUi.SWIPE_DOWN: _face.move(-1); break;
            default: return false;
        }
        return true;
    }
}

class GarminKeyboard extends WatchUi.TextPickerDelegate {
    private var _editor as Editor;

    function initialize(editor as Editor) {
        TextPickerDelegate.initialize();
        _editor = editor;
    }

    function onTextEntered(text as String, changed as Boolean) as Boolean {
        _editor.replace(text);
        return true;
    }

    function onCancel() as Boolean {
        return true;
    }
}
