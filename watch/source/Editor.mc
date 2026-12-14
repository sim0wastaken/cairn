import Toybox.System;
import Toybox.Lang;
import Toybox.Graphics;
import Toybox.WatchUi;

class Editor {
    private var _before as String = "";
    private var _after as String = "";
    private var _caps as Boolean = false;
    private var _numbers as Boolean = false;

    function value() as String {
        return _before + _after;
    }

    function replace(text as String) as Void {
        _before = text;
        _after = "";
        _caps = false;
        _numbers = false;
        WatchUi.requestUpdate();
    }

    private function part(text as String, start as Number, end as Number) as String {
        if (start >= end) { return ""; }
        return text.substring(start, end) as String;
    }

    function move(step as Number) as Void {
        var pos = _before.length() + step;
        var text = value();
        if (pos >= 0 && pos <= text.length()) {
            _before = part(text, 0, pos);
            _after = part(text, pos, text.length());
            WatchUi.requestUpdate();
        }
    }

    private function row(index as Number) as Array<String> {
        if (index == 3) { return [_numbers ? "abc" : "123", "space", "?", "OK"]; }
        if (_numbers) {
            if (index == 0) { return ["1","2","3","4","5","6","7","8","9","0"]; }
            if (index == 1) { return [".", ",", "'", "+", "-", "=", "/", "(", ")"]; }
            return ["è", "à", "ì", "ò", "ù", "!", ":", "_", "<"];
        }
        if (index == 0) { return ["q","w","e","r","t","y","u","i","o","p"]; }
        if (index == 1) { return ["a","s","d","f","g","h","j","k","l"]; }
        return ["^","z","x","c","v","b","n","m","<"];
    }

    private function edges(index as Number) as Array<Number> {
        if (index == 0) { return [28,64,100,136,172,208,244,280,316,352,388]; }
        if (index == 3) { return [54,123,246,294,362]; }
        return [19,61,103,145,187,229,271,313,355,397];
    }

    function keyAt(x as Number, y as Number) as String {
        if (y >= 329 && y < 382 && x >= 92 && x <= 324) { return "Shortcuts"; }
        if (y < 110 || y >= 326) { return ""; }
        var r = (y - 110) / 54;
        var stops = edges(r);
        for (var i = 0; i + 1 < stops.size(); ++i) {
            if (x >= stops[i] && x < stops[i + 1]) { return row(r)[i]; }
        }
        return "";
    }

    function enter(key as String, held as Boolean) as Void {
        if (key.equals("<")) {
            var n = _before.length() - 1;
            if (held) {
                while (n > 0 && !part(_before, n - 1, n).equals(" ")) { --n; }
            }
            _before = part(_before, 0, n);
        } else if (key.equals("^")) {
            _caps = !_caps;
        } else if (key.equals("abc") || key.equals("123")) {
            _numbers = !_numbers;
            _caps = false;
        } else if (value().length() < 500 && key.length() > 0) {
            if (key.equals("space")) { key = " "; }
            if (held) {
                var alt = {"a"=>"à","e"=>"è","i"=>"ì","o"=>"ò","u"=>"ù","?"=>"!", " "=>"."};
                if (!alt.hasKey(key)) { return; }
                key = alt[key] as String;
            }
            _before += _caps ? key.toUpper() : key;
            _caps = false;
        }
        WatchUi.requestUpdate();
    }

    private function icon(dc as Canvas, key as String, x as Number, y as Number) as Void {
        dc.setPenWidth(3);
        if (key.equals("^")) {
            dc.drawLine(x - 8, y, x, y - 8);
            dc.drawLine(x, y - 8, x + 8, y);
            dc.drawLine(x, y - 8, x, y + 9);
        } else {
            dc.drawLine(x - 9, y, x + 9, y);
            dc.drawLine(x - 9, y, x - 3, y - 6);
            dc.drawLine(x - 9, y, x - 3, y + 6);
        }
        dc.setPenWidth(1);
    }

    function draw(dc as Canvas, title as String, draft as Boolean) as Void {
        if (!System.getDeviceSettings().isTouchScreen) {
            var empty = value().length() == 0;
            center(dc, 94, Graphics.FONT_TINY, title, SKY);
            center(dc, 177, Graphics.FONT_SMALL, empty ? "Shortcuts" : fit(dc, value(), Graphics.FONT_SMALL, 338), SNOW);
            center(dc, 254, Graphics.FONT_XTINY, empty ? "START to choose" :
                (title.equals("Draft") ? "START to save" : "START to review"), LIME);
            center(dc, 314, Graphics.FONT_XTINY, "BACK to exit", MUTED);
            return;
        }
        chevron(dc, 125, 40, -1, SKY);
        center(dc, 34, Graphics.FONT_XTINY, title, SKY);
        if (value().length() > 0) {
            if (_before.length() > 0) { chevron(dc, 79, 79, -1, SKY); }
            if (_after.length() > 0) { chevron(dc, 337, 79, 1, SKY); }
        }
        if (value().length() == 0) {
            center(dc, 78, Graphics.FONT_TINY, "Type here", MUTED);
        } else {
            var left = _before;
            var right = _after;
            if (left.length() > 20) { left = part(left, left.length() - 20, left.length()); }
            if (right.length() > 8) { right = part(right, 0, 8); }
            var font = Graphics.FONT_TINY;
            while (dc.getTextWidthInPixels(left + right, font) + 8 > 224) {
                if (left.length() > right.length()) { left = part(left, 1, left.length()); }
                else { right = part(right, 0, right.length() - 1); }
            }
            var wl = dc.getTextWidthInPixels(left, font);
            var x = 208 - (wl + 8 + dc.getTextWidthInPixels(right, font)) / 2;
            dc.setColor(SNOW, Graphics.COLOR_TRANSPARENT);
            dc.drawText(x, 78, font, left, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
            dc.drawText(x + wl + 8, 78, font, right, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
            dc.setColor(LIME, Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(x + wl + 3, 64, 2, 28);
        }
        for (var r = 0; r < 4; ++r) {
            var keys = row(r);
            var stops = edges(r);
            var y = 110 + 54 * r;
            for (var i = 0; i < keys.size(); ++i) {
                var key = keys[i];
                var drawn = key.equals("^") || key.equals("<");
                var special = drawn || key.equals("123") || key.equals("abc") || key.equals("space");
                var active = key.equals("OK") || (_caps && key.equals("^"));
                var x = stops[i];
                var w = stops[i + 1] - x;
                dc.setColor(active ? LIME : (special ? 0x183040 : SLATE), Graphics.COLOR_TRANSPARENT);
                dc.fillRoundedRectangle(x + 1, y + 2, w - 3, 49, 10);
                dc.setColor(active ? INK : (special ? SKY : SNOW), Graphics.COLOR_TRANSPARENT);
                if (drawn) { icon(dc, key, x + w / 2 - 1, y + 26); }
                else {
                    dc.drawText(x + w / 2 - 1, y + 25, Graphics.FONT_XTINY, _caps && !special ? key.toUpper() : key,
                        Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
                }
            }
        }
        if (draft) {
            dotted(dc, 352, Graphics.FONT_XTINY, ["Draft", "Shortcuts"], [AMBER, SKY]);
        } else {
            dc.setColor(0x183040, Graphics.COLOR_TRANSPARENT);
            dc.fillRoundedRectangle(110, 331, 196, 46, 23);
            center(dc, 353, Graphics.FONT_XTINY, "Shortcuts", SKY);
        }
    }
}
