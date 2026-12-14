import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Time;

const LIME = 0xc4fc62;
const SKY = 0x85d7ff;
const AMBER = 0xffc367;
const INK = 0x0b1410;
const SNOW = 0xf3f7ff;
const MUTED = 0x8597a8;
const SLATE = 0x111c22;
const PITCH = 77;
function readerRows(height as Number) as Number {
    if (height<=37) { return 6; }
    var n = 185/height+1;
    return n<2 ? 2 : n;
}

function watchFont(size as Number) as FontType {
    if (Graphics has :getVectorFont) {
        try {
            var font = Graphics.getVectorFont({:face=>["RobotoMedium","RobotoRegular"],:size=>screenBounds().px(size)});
            if (font!=null) { return font; }
        } catch (e) {}
    }
    return Graphics.FONT_XTINY;
}

function center(dc as Canvas, y as Number, font as FontType, text as String, color as Number) as Void {
    dc.setColor(color, Graphics.COLOR_TRANSPARENT);
    var width = (y<52 || y>363) ? 203 : (y<77 || y>338 ? 262 : 334);
    if (dc.getTextWidthInPixels(text,font)>width) { font = Graphics.FONT_XTINY; }
    dc.drawText(208, y, font, fit(dc,text,font,width), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
}

function fit(dc as Canvas, text as String, font as FontType, pixels as Number) as String {
    if (dc.getTextWidthInPixels(text, font) <= pixels) { return text; }
    var low = 0;
    var high = text.length();
    while (low+1 < high) {
        var mid = (low+high)/2;
        if (dc.getTextWidthInPixels((text.substring(0,mid) as String)+"...",font)<=pixels) { low=mid; }
        else { high=mid; }
    }
    return (text.substring(0,low) as String)+"...";
}

function summit(dc as Canvas, x as Number, base as Number, k as Number) as Void {
    dc.setColor(SNOW, Graphics.COLOR_TRANSPARENT);
    dc.fillPolygon([[x - 32*k/2, base], [x + 2*k/2, base - 34*k/2], [x + 8*k/2, base]]);
    dc.setColor(SKY, Graphics.COLOR_TRANSPARENT);
    dc.fillPolygon([[x + 2*k/2, base - 34*k/2], [x + 9*k/2, base - 30*k/2], [x + 32*k/2, base], [x + 8*k/2, base]]);
}

function peak(dc as Canvas, x as Number, y as Number) as Void {
    summit(dc, x, y + 25, 3);
}

function dotted(dc as Canvas, y as Number, font as FontType, parts as Array<String>, colors as Array<Number>) as Void {
    var total = 22 * (parts.size() - 1);
    for (var i = 0; i < parts.size(); ++i) { total += dc.getTextWidthInPixels(parts[i], font); }
    if (total>330) {
        var limit = (330 - 22*(parts.size()-1))/parts.size();
        total = 22*(parts.size()-1);
        for (var k=0; k<parts.size(); ++k) {
            parts[k]=fit(dc,parts[k],font,limit);
            total += dc.getTextWidthInPixels(parts[k],font);
        }
    }
    var x = 208 - total / 2;
    for (var i = 0; i < parts.size(); ++i) {
        if (i > 0) {
            dc.setColor(MUTED, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(x + 11, y, 2);
            x += 22;
        }
        dc.setColor(colors[i], Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, font, parts[i], Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        x += dc.getTextWidthInPixels(parts[i], font);
    }
}

function readout(dc as Canvas, y as Number, running as Number, waiting as Number, partial as Boolean) as Void {
    var run = running + (partial ? "+" : "");
    var wait = partial && waiting==0 ? "?" : waiting+(partial ? "+" : "");
    if (dc.getTextWidthInPixels(run+" running"+wait+" waiting",Graphics.FONT_XTINY)>304) {
        dotted(dc,y,Graphics.FONT_XTINY,[run+" run",wait+" wait"],[SNOW,waiting>0 || partial ? AMBER : MUTED]);
        return;
    }
    if (partial) {
        dotted(dc,y,Graphics.FONT_XTINY,[running+"+ running",waiting==0 ? "? waiting" : waiting+"+ waiting"],[MUTED,AMBER]);
        return;
    }
    var big = Graphics.FONT_SMALL;
    var small = Graphics.FONT_XTINY;
    var drop = (dc.getFontHeight(big) - dc.getFontHeight(small)) * 3 / 10;
    var texts = ["" + running, "running", "" + waiting, "waiting"];
    var fonts = [big, small, big, small] as Array<FontType>;
    var colors = [SNOW, MUTED, waiting > 0 ? AMBER : SNOW, waiting > 0 ? AMBER : MUTED];
    var total = 6 + 26 + 6;
    for (var i = 0; i < 4; ++i) { total += dc.getTextWidthInPixels(texts[i], fonts[i]); }
    if (total > 302) {
        dotted(dc, y, small, ["Running " + running, "Waiting " + waiting], [SNOW, waiting > 0 ? AMBER : MUTED]);
        return;
    }
    var x = 208 - total / 2;
    for (var i = 0; i < 4; ++i) {
        if (i == 2) {
            dc.setColor(MUTED, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(x + 13, y + drop, 2);
            x += 26;
        }
        dc.setColor(colors[i], Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, i % 2 == 0 ? y : y + drop, fonts[i], texts[i], Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        x += dc.getTextWidthInPixels(texts[i], fonts[i]) + (i % 2 == 0 ? 6 : 0);
    }
}

function menuTop(count as Number) as Number {
    return count == 4 ? 80 : (count == 3 ? 100 : (count == 2 ? 141 : 175));
}

function menuPitch(count as Number) as Number {
    return count == 4 ? 64 : PITCH;
}

function menu(dc as Canvas, labels as Array<String>, index as Number, title as String, footer as String) as Void {
    var four = labels.size() == 4;
    var h = four ? 58 : 69;
    var heading = dc.getTextWidthInPixels(title,Graphics.FONT_TINY)>240 ? watchFont(23) : Graphics.FONT_TINY;
    center(dc, four ? 49 : (labels.size() == 3 ? 62 : 92), heading, fit(dc,title,heading,240), SKY);
    for (var i = 0; i < labels.size(); ++i) {
        var top = menuTop(labels.size()) + menuPitch(labels.size()) * i;
        var active = i == index;
        dc.setColor(active ? LIME : SLATE, Graphics.COLOR_TRANSPARENT);
        var pad = four && (i==0 || i==3) ? 58 : 47;
        dc.fillRoundedRectangle(pad, top, 416-2*pad, h, h/2);
        var font = four ? Graphics.FONT_TINY : Graphics.FONT_SMALL;
        center(dc, top+h/2, font, fit(dc,labels[i],font,396-2*pad), active ? INK : SNOW);
    }
    center(dc, 356, Graphics.FONT_XTINY, fit(dc,footer,Graphics.FONT_XTINY,246), MUTED);
}

function wrap(dc as Canvas, text as String) as Array<String> {
    return wrapAt(dc,text,Graphics.FONT_TINY,324);
}

function wrapAt(dc as Canvas, text as String, font as FontType, width as Number) as Array<String> {
    var lines = [] as Array<String>;
    var line = "";
    var word = "";
    var chars = (text + " ").toCharArray();
    for (var i = 0; i < chars.size(); ++i) {
        var ch = chars[i].toString();
        if (ch.equals(" ") || ch.equals("\n")) {
            if (word.length() > 0) {
                var joined = line.length() > 0 ? line + " " + word : word;
                if (dc.getTextWidthInPixels(joined, font) > width) {
                    lines.add(line);
                    line = word;
                } else {
                    line = joined;
                }
                word = "";
            }
            if (ch.equals("\n") && line.length()>0) {
                lines.add(line);
                line = "";
            }
        } else {
            if (dc.getTextWidthInPixels(word + ch, font) > width) {
                if (line.length() > 0) { lines.add(line); line = ""; }
                var split = word.length();
                for (var j=word.length()-1; j>=word.length()/2; --j) {
                    var sep = word.substring(j,j+1);
                    if ("-".equals(sep) || "/".equals(sep) || "_".equals(sep)) { split=j+1; break; }
                }
                lines.add(word.substring(0,split) as String);
                word = word.substring(split,word.length()) as String;
            }
            word += ch;
        }
    }
    if (line.length() > 0 || lines.size() == 0) { lines.add(line); }
    return lines;
}

function footerButton(dc as Canvas, label as String) as Void {
    dc.setColor(LIME, Graphics.COLOR_TRANSPARENT);
    dc.fillRoundedRectangle(98, 312, 220, 56, 28);
    var font = dc.getTextWidthInPixels(label,Graphics.FONT_TINY)>196 ? watchFont(28) : Graphics.FONT_TINY;
    center(dc, 340, font, fit(dc,label,font,196), INK);
}

function stateLabel(state as String) as String {
    if (state.equals("waiting")) { return "Waiting"; }
    if (state.equals("running")) { return "Running"; }
    if (state.equals("starting")) { return "Starting"; }
    if (state.equals("ready")) { return "Ready"; }
    return "Stopped";
}

function age(updated as Number) as String {
    var s = Time.now().value() - updated;
    if (s < 60) { return "now"; }
    if (s < 3600) { return (s/60)+"m"; }
    if (s < 86400) { return (s/3600)+"h"; }
    return (s/86400)+"d";
}

function position(dc as Canvas, index as Number, n as Number) as Void {
    var label = (index+1) + " / " + n;
    center(dc, 44, Graphics.FONT_XTINY, label, MUTED);
    if (n < 2) { return; }
    var half = dc.getTextWidthInPixels(label, Graphics.FONT_XTINY) / 2 + 18;
    dc.setPenWidth(2);
    dc.drawLine(208 - half, 38, 208 - half - 6, 44);
    dc.drawLine(208 - half - 6, 44, 208 - half, 50);
    dc.drawLine(208 + half, 38, 208 + half + 6, 44);
    dc.drawLine(208 + half + 6, 44, 208 + half, 50);
    dc.setPenWidth(1);
}

function threadCard(dc as Canvas, data as Dictionary, index as Number, n as Number, unread as Boolean) as Void {
    position(dc,index,n);
    var state = data["state"] as String;
    var tone = state.equals("waiting") ? AMBER : (state.equals("running") ? SNOW : MUTED);
    var project = data["project"] as String;
    var heading = dc.getTextWidthInPixels(project,Graphics.FONT_TINY)>290 ? watchFont(26) : Graphics.FONT_TINY;
    center(dc, 86, heading, fit(dc,project,heading,290), SKY);
    dotted(dc, 120, Graphics.FONT_XTINY, [stateLabel(state), age(data["updated"] as Number)], [tone, MUTED]);
    var lines = wrap(dc, data["name"] as String);
    for (var i = 0; i < 3 && i < lines.size(); ++i) {
        var line = lines[i];
        if (i == 2 && lines.size() > 3) { line = fit(dc,line+"...",Graphics.FONT_TINY,324); }
        center(dc, 200 + i * 36 - (lines.size() >= 3 ? 36 : (lines.size()-1)*18), Graphics.FONT_TINY, line, SNOW);
    }
    var model = fit(dc, (data["pinned"] == true ? "* " : "") + (data["model"] as String), Graphics.FONT_XTINY, 220);
    if (data.hasKey("prs") && (data["prs"] as Number)>0) {
        dotted(dc, 280, Graphics.FONT_XTINY, [(data["prs"] as Number)+" PR", model], [MUTED, MUTED]);
    } else {
        center(dc, 280, Graphics.FONT_XTINY, model, MUTED);
    }
    footerButton(dc, unread ? "Read update" : "Open");
}

function pickerCard(dc as Canvas, title as String, value as String, index as Number, n as Number) as Void {
    position(dc,index,n);
    center(dc, 98, Graphics.FONT_TINY, title, SKY);
    var lines = wrap(dc, value);
    var visible = lines.size() > 4 ? 4 : lines.size();
    for (var i = 0; i < visible; ++i) {
        var line = lines[i];
        if (i == 3 && lines.size() > 4) { line = fit(dc,line+"...",Graphics.FONT_TINY,324); }
        center(dc, 206 - (visible-1)*20 + i*40, Graphics.FONT_TINY, line, SNOW);
    }
    footerButton(dc, "Select");
}

function page(dc as Canvas, title as String, lines as Array<String>, index as Number, last as String, body as FontType, caption as FontType) as Void {
    var height = dc.getFontHeight(body);
    var rows = readerRows(height);
    var pitch = height>37 ? height : 37;
    var pages = (lines.size() + rows - 1) / rows;
    var counter = pages > 1 ? "    "+(index+1)+" / "+pages : "";
    center(dc, 56, caption, fit(dc,title,caption,244-dc.getTextWidthInPixels(counter,caption))+counter, SKY);
    var left = lines.size() - index * rows;
    var visible = left < rows ? left : rows;
    var start = 192-(visible-1)*pitch/2;
    dc.setColor(SNOW, Graphics.COLOR_TRANSPARENT);
    for (var i = 0; i < visible; ++i) {
        dc.drawText(50, start+i*pitch, body, lines[index*rows+i], Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
    }
    footerButton(dc, left > rows ? "Next" : last);
}

function chevron(dc as Canvas, x as Number, y as Number, dir as Number, tone as Number) as Void {
    dc.setColor(tone, Graphics.COLOR_TRANSPARENT);
    dc.setPenWidth(3);
    dc.drawLine(x - 4*dir, y - 7, x + 3*dir, y);
    dc.drawLine(x + 3*dir, y, x - 4*dir, y + 7);
    dc.setPenWidth(1);
}

function quickRows(dc as Canvas, titles as Array<String>, index as Number) as Void {
    var start = index / 3 * 3;
    center(dc, 60, Graphics.FONT_TINY, "Shortcuts", SKY);
    for (var i = 0; i < 3 && start + i < titles.size(); ++i) {
        var y = 100 + PITCH * i;
        var active = start + i == index;
        dc.setColor(active ? LIME : SLATE, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(47, y, 322, 69, 34);
        center(dc, y+34, Graphics.FONT_TINY, fit(dc, titles[start+i], Graphics.FONT_TINY, 286), active ? INK : SNOW);
    }
    if (titles.size() > 3) {
        center(dc, 354, Graphics.FONT_XTINY, "More   " + (index/3 + 1) + "/" + ((titles.size()+2)/3), SKY);
        chevron(dc, 286, 354, 1, SKY);
    }
}
