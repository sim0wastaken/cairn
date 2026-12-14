import Toybox.Activity;
import Toybox.Application;
import Toybox.Communications;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.WatchUi;

class SkiApp extends Application.AppBase {
    function initialize() { AppBase.initialize(); }
    function getInitialView() as [Views] or [Views, InputDelegates] {
        var field = new SkiField();
        return [field, new SkiTap(field)];
    }
}

class SkiTap extends WatchUi.InputDelegate {
    private var _field as SkiField;

    function initialize(field as SkiField) {
        InputDelegate.initialize();
        _field = field;
    }

    function onTap(event as ClickEvent) as Boolean {
        _field.tap();
        return true;
    }
}

class SkiField extends WatchUi.DataField {
    private var _screen as Viewport = screenBounds();
    private var _connection as Connection = new Connection("ski");
    private var _running as Number = 0;
    private var _waiting as Number = 0;
    private var _total as Number = 0;
    private var _focus as String = "";
    private var _last as Number = 0;
    private var _attempt as Number = 0;
    private var _busy as Boolean = false;
    private var _failed as Boolean = false;
    private var _partial as Boolean = false;
    private var _tapped as Number = 0;
    private var _fMicro as FontType = Graphics.FONT_XTINY;
    private var _fMeta as FontType = Graphics.FONT_XTINY;

    function initialize() {
        DataField.initialize();
        var faces = ["RobotoMedium", "RobotoRegular"] as Array<String>;
        _fMicro = loadFont(faces, 23, Graphics.FONT_XTINY);
        _fMeta = loadFont(faces, 27, Graphics.FONT_XTINY);
    }

    private function loadFont(faces as Array<String>, size as Number, fallback as FontType) as FontType {
        if (Graphics has :getVectorFont) {
            try {
                var font = Graphics.getVectorFont({:face => faces, :size => _screen.px(size)});
                if (font != null) { return font; }
            } catch (e) {}
        }
        return fallback;
    }

    // Garmin calls compute even when another page is visible. Only the displayed field needs a refresh.
    function compute(info as Activity.Info) as Void {}

    function tap() as Void {
        _tapped = Time.now().value();
        refresh(_tapped, 10);
        WatchUi.requestUpdate();
    }

    private function refresh(now as Number, interval as Number) as Void {
        var limit = _busy && interval < 60 ? 60 : interval;
        if (_attempt > 0 && now >= _attempt && now - _attempt < limit) { return; }
        _attempt = now;
        _busy = true;
        try {
            if (!_connection.ready()) {
                if (_connection.pending() || _connection.retry()) { _connection.claim(method(:paired)); }
                else { _busy = false; }
                return;
            }
            Communications.makeWebRequest(_connection.endpoint, {}, {
                :method=>Communications.HTTP_REQUEST_METHOD_POST,
                :headers=>{"Authorization"=>_connection.auth, "Content-Type"=>Communications.REQUEST_CONTENT_TYPE_JSON},
                :responseType=>Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
            }, method(:received));
        } catch (e) { _busy = false; _failed = true; }
    }

    function paired(code as Number, data as Communications.ContentType or Null) as Void {
        _busy = false;
        _connection.complete(code,data);
        if (_connection.ready()) { _attempt = 0; }
        WatchUi.requestUpdate();
    }

    function received(code as Number, data as Communications.ContentType or Null) as Void {
        _busy = false;
        _failed = true;
        if (code == 401 && AUTH.length()==0) {
            _connection.auth = "";
            _connection.problem = "Get a new code";
            _last = 0;
        }
        if (code == 200 && data instanceof Dictionary && data["running"] instanceof Number
                && data["waiting"] instanceof Number && data["total"] instanceof Number) {
            _running = data["running"] as Number;
            _waiting = data["waiting"] as Number;
            _total = data["total"] as Number;
            _partial = data["partial"] instanceof Boolean ? data["partial"] as Boolean : false;
            _focus = data["focus"] instanceof String ? data["focus"] as String : "";
            _last = Time.now().value();
            _failed = false;
        }
    }

    private function focusLabel() as String {
        switch (_focus) {
            case "waiting": return "Waiting";
            case "running": return "Running";
            case "starting": return "Starting";
            case "ready": return "Ready";
            case "stopped": return "Stopped";
        }
        return "";
    }

    private function focusColor(ice as Number, lime as Number, amber as Number) as Number {
        if (_focus.equals("ready")) { return lime; }
        if (_focus.equals("waiting") || _focus.equals("stopped")) { return amber; }
        return ice;
    }

    private function label(dc as Canvas, x as Number, y as Number, font as FontType, text as String, color as Number) as Void {
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, font, text, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    private function drawDotText(dc as Canvas, cx as Number, y as Number, font as FontType, text as String,
            dotColor as Number, textColor as Number, dotR as Number) as Void {
        var tw = dc.getTextWidthInPixels(text, font);
        var gap = dotR * 2 + 8;
        var startX = cx - (tw + gap) / 2;
        dc.setColor(dotColor, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(startX + dotR, y, dotR);
        dc.setColor(textColor, Graphics.COLOR_TRANSPARENT);
        dc.drawText(startX + gap, y, font, text, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    private function drawHeader(dc as Canvas, cx as Number, y as Number, clockText as String,
            ice as Number, ink as Number) as Void {
        var brand = "Cairn";
        var w1 = dc.getTextWidthInPixels(brand, _fMeta);
        var w2 = dc.getTextWidthInPixels(clockText, _fMeta);
        var startX = cx - (w1 + 20 + w2) / 2;
        dc.setColor(ice, Graphics.COLOR_TRANSPARENT);
        dc.drawText(startX, y, _fMeta, brand, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.fillCircle(startX + w1 + 10, y, 2);
        dc.setColor(ink, Graphics.COLOR_TRANSPARENT);
        dc.drawText(startX + w1 + 20, y, _fMeta, clockText, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    private function drawPair(dc as Canvas, cx as Number, y as Number, font as FontType, runText as String,
            waitText as String, runColor as Number, waitColor as Number, sepColor as Number, sepH as Number) as Void {
        var rw = dc.getTextWidthInPixels(runText, font);
        var ww = dc.getTextWidthInPixels(waitText, font);
        var sepGap = sepH >= 28 ? 26 : 18;
        var startX = cx - (rw + sepGap + ww) / 2;
        dc.setColor(runColor, Graphics.COLOR_TRANSPARENT);
        dc.drawText(startX, y, font, runText, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        var sx = startX + rw + sepGap / 2;
        var tilt = sepH / 5;
        dc.setColor(sepColor, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        dc.drawLine(sx - tilt, y + sepH / 2, sx + tilt, y - sepH / 2);
        dc.setPenWidth(1);
        dc.setColor(waitColor, Graphics.COLOR_TRANSPARENT);
        dc.drawText(startX + rw + sepGap, y, font, waitText, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    private function ageLabel(elapsed as Number, shortForm as Boolean) as String {
        if (elapsed < 60) { return shortForm ? "<1m" : "Now"; }
        var mins = elapsed / 60;
        if (mins < 60) { return mins + (shortForm ? "m" : " min"); }
        return (mins / 60) + (shortForm ? "h" : " h");
    }

    private function fitPairFont(dc as Canvas, runText as String, waitText as String, maxW as Number,
            preferred as FontDefinition) as FontDefinition {
        var font = waitText.equals("?") ? Graphics.FONT_SMALL : preferred;
        if (dc.getTextWidthInPixels(runText, font) + dc.getTextWidthInPixels(waitText, font) + 28 > maxW) {
            if (font == Graphics.FONT_NUMBER_MEDIUM) { font = Graphics.FONT_NUMBER_MILD; }
        }
        if (dc.getTextWidthInPixels(runText, font) + dc.getTextWidthInPixels(waitText, font) + 26 > maxW) {
            if (font == Graphics.FONT_NUMBER_MILD) { font = Graphics.FONT_SMALL; }
        }
        if (dc.getTextWidthInPixels(runText, font) + dc.getTextWidthInPixels(waitText, font) + 20 > maxW) {
            font = Graphics.FONT_XTINY;
        }
        return font;
    }

    private function compact(dc as Canvas, w as Number, h as Number, valid as Boolean, stale as Boolean,
            elapsed as Number, ink as Number, muted as Number, ice as Number, lime as Number,
            amber as Number, divider as Number) as Void {
        var obs = getObscurityFlags();
        var obTop = (obs & WatchUi.DataField.OBSCURE_TOP) != 0;
        var obBot = (obs & WatchUi.DataField.OBSCURE_BOTTOM) != 0;
        var obLeft = (obs & WatchUi.DataField.OBSCURE_LEFT) != 0;
        var obRight = (obs & WatchUi.DataField.OBSCURE_RIGHT) != 0;
        var dy = obTop && !obBot ? (h >= 160 ? 12 : 8) : (obBot && !obTop ? (h >= 160 ? -12 : -8) : 0);
        var dx = obLeft && !obRight ? (w <= 220 ? 10 : 0) : (obRight && !obLeft ? (w <= 220 ? -10 : 0) : 0);
        var cx = w / 2 + dx;
        var cy = h / 2 + dy;

        var dotColor = _busy ? (stale ? amber : ice) : (!valid || stale ? amber : lime);
        var runText = "" + _running;
        var waitText = _partial && _waiting==0 ? "?" : "" + _waiting;
        var runColor = _running > 0 ? lime : ink;
        var waitColor = _partial || _waiting > 0 ? amber : ink;
        var sepColor = stale ? amber : divider;
        var fallbackText = _failed || _last != 0 ? "Offline" : "...";
        var fallbackColor = _failed || _last != 0 ? amber : ice;
        var maxW = w - (w <= 220 ? 34 : 76);

        if (maxW < 154 || (h < 78 && maxW < 230)) {
            var small = valid ? runText + "/" + waitText : fallbackText;
            if (dc.getTextWidthInPixels(small, Graphics.FONT_XTINY) > w - 2*dx.abs()) {
                small = valid ? waitText : "-";
            }
            label(dc, cx, cy, Graphics.FONT_XTINY, small, valid ? (stale ? amber : waitColor) : fallbackColor);
            return;
        }
        if (h < 78) {
            var font = valid ? fitPairFont(dc, runText, waitText, maxW - 78, Graphics.FONT_SMALL) : Graphics.FONT_SMALL;
            var tagW = dc.getTextWidthInPixels("Cairn", _fMicro);
            var valW = valid ? dc.getTextWidthInPixels(runText, font) + dc.getTextWidthInPixels(waitText, font) + 18 :
                dc.getTextWidthInPixels(fallbackText, font);
            var startX = cx - (6 + 6 + tagW + 14 + valW) / 2;
            dc.setColor(dotColor, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(startX + 3, cy, 3);
            dc.setColor(ice, Graphics.COLOR_TRANSPARENT);
            dc.drawText(startX + 12, cy, _fMicro, "Cairn", Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
            var valCx = startX + 12 + tagW + 14 + valW / 2;
            if (valid) {
                drawPair(dc, valCx, cy, font, runText, waitText, runColor, waitColor, sepColor, 20);
            } else {
                label(dc, valCx, cy, font, fallbackText, fallbackColor);
            }
            return;
        }

        if (w >= 340 && h >= 170) {
            drawDotText(dc, cx, cy - 60, _fMicro, "RUNNING / WAITING", dotColor, muted, 4);
            if (valid) {
                var bigFont = fitPairFont(dc, runText, waitText, maxW, Graphics.FONT_NUMBER_MEDIUM);
                var sepH = bigFont == Graphics.FONT_NUMBER_MEDIUM ? 46 : (bigFont == Graphics.FONT_NUMBER_MILD ? 34 : 22);
                drawPair(dc, cx, cy + 2, bigFont, runText, waitText, runColor, waitColor, sepColor, sepH);
                var ageStr = _busy ? "Syncing" : (_failed ? (elapsed >= 60 ? "Offline " + ageLabel(elapsed, true) : "Offline") :
                    (elapsed < 60 ? "Now" : ageLabel(elapsed, true) + " ago"));
                var detail = focusLabel();
                if (_partial && !_failed && !_busy) { ageStr = "Partial"; }
                var totals = _total == 1 ? "1 thread" : _total+" threads";
                label(dc, cx, cy + 60, _fMicro, (detail.length() > 0 ? "Following · "+detail : totals) + " / " + ageStr,
                    stale ? amber : focusColor(ice,lime,amber));
            } else {
                label(dc, cx, cy + 2, Graphics.FONT_SMALL, fallbackText, fallbackColor);
                var sub = _busy ? "Syncing" : (_last > 0 && elapsed >= 60 ? ageLabel(elapsed, false) + " ago" : "Cairn Ski");
                label(dc, cx, cy + 56, _fMicro, sub, stale ? amber : muted);
            }
            return;
        }

        var header = "Cairn";
        var headerColor = muted;
        if (valid && stale) {
            var staleTag = _failed && elapsed < 60 ? "Offline" : "Cairn  " + ageLabel(elapsed, true);
            if (_partial && !_failed) { staleTag = "Partial"; }
            if (dc.getTextWidthInPixels(staleTag, _fMicro) + 16 <= maxW) {
                header = staleTag;
                headerColor = amber;
            }
        } else if (valid && focusLabel().length()>0) {
            header = "* "+focusLabel();
            headerColor = focusColor(ice,lime,amber);
        } else if (w >= 300) {
            var wideTitle = "RUNNING / WAITING";
            if (dc.getTextWidthInPixels(wideTitle, _fMicro) + 16 <= maxW) { header = wideTitle; }
        }

        var labelOffset = h >= 120 ? 30 : (h >= 96 ? 24 : 20);
        var valueOffset = h >= 120 ? 16 : (h >= 96 ? 15 : 14);
        drawDotText(dc, cx, cy - labelOffset, _fMicro, header, dotColor, headerColor, 3);

        if (valid) {
            var pref = h >= 106 ? Graphics.FONT_NUMBER_MILD : Graphics.FONT_SMALL;
            var valFont = fitPairFont(dc, runText, waitText, maxW, pref);
            var slashH = valFont == Graphics.FONT_NUMBER_MILD ? 34 : (valFont == Graphics.FONT_SMALL ? 22 : 16);
            drawPair(dc, cx, cy + valueOffset, valFont, runText, waitText, runColor, waitColor, sepColor, slashH);
        } else {
            var fbFont = h < 90 || w < 185 ? Graphics.FONT_XTINY : Graphics.FONT_SMALL;
            label(dc, cx, cy + valueOffset, fbFont, fallbackText, fallbackColor);
        }
    }

    private function ridge(dc as Canvas, day as Boolean) as Void {
        // Minimalist Cervino silhouette from Cervinia with setting sun behind the eastern col.
        dc.setColor(day ? 0xffe9cc : 0x301909, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(278, 108, 25);
        dc.setColor(day ? 0xeb8418 : 0xffb84d, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(278, 108, 16);

        dc.setColor(day ? 0xcde0ed : 0x142736, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([[62, 136], [116, 109], [145, 117], [178, 99], [202, 136]]);
        dc.fillPolygon([[246, 136], [282, 118], [311, 104], [354, 136]]);

        dc.setColor(day ? 0x163c57 : 0x1c4563, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([[106, 136], [144, 120], [170, 99], [184, 94], [202, 75],
            [215, 66], [225, 76], [237, 102], [258, 122], [294, 136]]);

        dc.setColor(day ? 0x2b7ba8 : 0x6bc7f5, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([[106, 136], [144, 120], [170, 99], [184, 94], [202, 75],
            [215, 66], [209, 85], [215, 91], [195, 113], [170, 126], [144, 136]]);

        dc.setColor(day ? 0xedf7ff : 0xf0f9ff, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([[142, 136], [171, 117], [193, 97], [205, 79], [213, 69],
            [206, 86], [211, 91], [191, 111], [164, 128]]);

        dc.setColor(day ? 0x0e2a40 : 0x112d42, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([[215, 66], [225, 76], [237, 102], [258, 122], [234, 116],
            [220, 98], [222, 86]]);

        dc.setColor(day ? 0xb8cddb : 0x274b63, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(1);
        dc.drawLine(62, 136, 354, 136);
    }

    function onUpdate(raw as Dc) as Void {
        var now = Time.now().value();
        refresh(now, 120);
        var w = _screen.units(raw.getWidth());
        var h = _screen.units(raw.getHeight());
        var full = w>=408 && h>=408;
        var frame = new Viewport(_screen.side,_screen.side);
        if (full) {
            frame = new Viewport(raw.getWidth(),raw.getHeight());
            w = 416;
            h = 416;
        }
        var dc = new Canvas(raw,frame);
        var day = getBackgroundColor() == Graphics.COLOR_WHITE;
        var bg = day ? Graphics.COLOR_WHITE : Graphics.COLOR_BLACK;
        var ink = day ? 0x0a131c : 0xf5f9ff;
        var muted = day ? 0x4a6173 : 0x8ea6ba;
        var ice = day ? 0x0e5e8c : 0x7ed4ff;
        var lime = day ? 0x166b3a : 0xc4fc62;
        var amber = day ? 0xb84e00 : 0xffbe55;
        var divider = day ? 0xc6d5df : 0x223847;
        var elapsed = _last > 0 && now > _last ? now - _last : 0;
        var valid = _last > 0 && elapsed < 900;
        var stale = _partial || _failed || (_last > 0 && elapsed > 300);

        raw.setColor(ink, bg);
        raw.clear();

        if (!_connection.ready()) {
            var hint = _connection.pending() ? "Pairing" : _connection.problem;
            if (hint.length()==0) { hint = "Pair in Connect IQ"; }
            if (full) {
                ridge(dc,day);
                label(dc,w/2,195,Graphics.FONT_SMALL,"Cairn Ski",ink);
                label(dc,w/2,249,_fMeta,hint,ice);
                label(dc,w/2,295,_fMicro,"Set up before skiing",ink);
            } else {
                label(dc,w/2,h/2,_fMicro,w<130 ? "Pair" : (w<250 ? "Pair Ski" : hint),ice);
            }
            return;
        }

        if (!full) {
            compact(dc, w, h, valid, stale, elapsed, ink, muted, ice, lime, amber, divider);
            return;
        }

        var x = w / 2;
        var clock = System.getClockTime();
        drawHeader(dc, x, 40, clock.hour.format("%02d") + ":" + clock.min.format("%02d"), ice, ink);
        ridge(dc, day);

        dc.setColor(divider, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(1);
        dc.drawLine(x, 162, x, 282);

        var runText = valid ? "" + _running : "-";
        var waitText = valid ? (_partial && _waiting==0 ? "?" : "" + _waiting) : "-";
        var numFont = Graphics.FONT_NUMBER_THAI_HOT;
        if (dc.getTextWidthInPixels(runText, numFont) > 152 || dc.getTextWidthInPixels(waitText, numFont) > 152) {
            numFont = Graphics.FONT_NUMBER_HOT;
        }
        if (dc.getTextWidthInPixels(runText, numFont) > 152 || dc.getTextWidthInPixels(waitText, numFont) > 152) {
            numFont = Graphics.FONT_NUMBER_MEDIUM;
        }

        var lx = x - 90;
        var rx = x + 90;
        var runColor = !valid ? muted : (_running > 0 ? lime : ink);
        var waitColor = !valid ? muted : (_partial || _waiting > 0 ? amber : ink);
        label(dc, lx, 207, numFont, runText, runColor);
        label(dc, rx, 207, waitText.equals("?") ? Graphics.FONT_LARGE : numFont, waitText, waitColor);
        label(dc, lx, 277, _fMicro, "RUNNING", muted);
        label(dc, rx, 277, _fMicro, "WAITING", valid && _waiting > 0 ? amber : muted);

        var totalText = !valid ? "Cairn Ski" : (_total == 1 ? "1 open thread" : _total + " open threads");
        var focus = valid ? focusLabel() : "";
        if (valid && !stale && _waiting>0 && focus.length()>0 && !_focus.equals("waiting")) {
            label(dc,x,319,_fMeta,"Waiting elsewhere",amber);
        } else if (focus.length() > 0) {
            drawDotText(dc, x, 319, _fMeta, "Following  /  "+focus, stale ? amber : focusColor(ice,lime,amber), ink, 5);
        } else { label(dc, x, 319, _fMeta, totalText, ice); }

        var status = "Now";
        var statusColor = lime;
        if (_busy) {
            status = "Syncing";
            statusColor = stale ? amber : ice;
        } else if (_failed) {
            status = _last > 0 && elapsed >= 60 ? "Offline  " + ageLabel(elapsed, false) : "Offline";
            statusColor = amber;
        } else if (_last == 0) {
            status = "Waiting";
            statusColor = ice;
        } else if (elapsed >= 900) {
            status = "Offline  " + ageLabel(elapsed, false);
            statusColor = amber;
        } else if (elapsed < 60) {
            status = "Now";
            statusColor = lime;
        } else {
            status = ageLabel(elapsed, false) + " ago";
            statusColor = stale ? amber : lime;
        }
        if (_partial && !_failed && !_busy && valid) {
            status = "Partial sync";
            statusColor = amber;
        } else if (!_busy && valid && !_failed && now >= _tapped && now - _tapped < 5) {
            status = elapsed + "s ago";
        }
        drawDotText(dc, x, 358, _fMicro, status, statusColor, statusColor, 4);
    }
}
