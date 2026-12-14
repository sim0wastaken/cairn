import Toybox.Application.Storage;
import Toybox.Application.Properties;
import Toybox.Background;
import Toybox.Communications;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Notifications;
import Toybox.System;
import Toybox.Time;
import Toybox.WatchUi;

(:background, :glance)
function focusStatus(state as String) as String {
    switch (state) {
        case "waiting": return "Needs you";
        case "ready": return "Ready";
        case "stopped": return "Stopped";
        case "starting": return "Starting";
        case "running": return "Running";
    }
    return "";
}

(:background)
module Inbox {
    function saved(key as String) as Dictionary {
        var value = Storage.getValue(key);
        if (value instanceof Dictionary) { return value as Dictionary; }
        return {};
    }

    function compare(old as Dictionary, next as Dictionary, unread as Dictionary) as Dictionary {
        var result = {};
        var keys = next.keys();
        for (var i = 0; i < keys.size(); ++i) {
            var key = keys[i] as String;
            var stamp = next[key] as String;
            if (stamp.find("r") == 0) { continue; }
            var changed = old.hasKey(key) ? !stamp.equals(old[key] as String) : old.size()>0 && stamp.find("w")==0;
            if (changed || (unread.hasKey(key) && stamp.equals(unread[key] as String))) { result[key] = stamp; }
        }
        return result;
    }

    function update(data as Dictionary) as Number {
        if (data["partial"]==true || !(data["states"] instanceof Dictionary)) { return 0; }
        var previous = saved("states");
        var states = data["states"] as Dictionary;
        var unread = compare(previous, states, saved("unread"));
        var changed = 0;
        var keys = unread.keys();
        for (var i = 0; i < keys.size(); ++i) {
            var key = keys[i] as String;
            if (!previous.hasKey(key) || !(unread[key] as String).equals(previous[key] as String)) {
                if (!data.hasKey("focusKey") || (key as String).equals(data["focusKey"] as String) ||
                    (unread[key] as String).find("w")==0) { ++changed; }
            }
        }
        Storage.setValue("states", states as Storage.ValueType);
        Storage.setValue("unread", unread as Storage.ValueType);
        var focus = data["focus"] instanceof String ? data["focus"] as String : "";
        Storage.setValue("counts", [Time.now().value(), data["running"] as Number, data["waiting"] as Number, focus]);
        return changed;
    }

    function opened(key as String, stamp as String) as Void {
        var unread = saved("unread");
        var states = saved("states");
        if (unread.hasKey(key)) { unread.remove(key); Storage.setValue("unread", unread as Storage.ValueType); }
        if (states.hasKey(key)) { states[key] = stamp; Storage.setValue("states", states as Storage.ValueType); }
    }

    function until() as Number {
        var value = Storage.getValue("alertsUntil");
        return value instanceof Number ? value : 0;
    }

    function stop() as Void {
        Storage.deleteValue("alertsUntil");
        Background.deleteTemporalEvent();
    }

    function active() as Boolean { return until() > Time.now().value(); }

    function arm() as Void {
        Background.registerForTemporalEvent(new Time.Moment(Time.now().value()+305));
    }

    function start(hours as Number) as Boolean {
        try {
            arm();
            Storage.setValue("alertsUntil", Time.now().value()+hours*3600);
            return true;
        } catch (e) { stop(); return false; }
    }
}

(:background)
class AlertService extends System.ServiceDelegate {
    private var _until as Number = 0;
    private var _started as Number = 0;

    function initialize() { ServiceDelegate.initialize(); }

    function onTemporalEvent() as Void {
        _until = Inbox.until();
        _started = Time.now().value();
        if (!Inbox.active()) { Inbox.stop(); Background.exit(null); return; }
        try {
            if (Time.now().value()+305 < _until) { Inbox.arm(); }
            var endpoint = ENDPOINT;
            var auth = AUTH;
            if (auth.length()==0) {
                var device = Storage.getValue("device");
                if (!(device instanceof Array) || device.size()!=3 ||
                    !(device[0] as String).equals(Properties.getValue("pairCode") as String?)) {
                    Background.exit(null);
                    return;
                }
                endpoint = device[2] as String;
                auth = "Bearer " + (device[1] as String);
            }
            Communications.makeWebRequest(endpoint, {"op"=>"pulse"}, {
                :method=>Communications.HTTP_REQUEST_METHOD_POST,
                :headers=>{"Authorization"=>auth, "Content-Type"=>Communications.REQUEST_CONTENT_TYPE_JSON},
                :responseType=>Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
            }, method(:received));
        } catch (e) { Background.exit(null); }
    }

    function received(code as Number, data as Communications.ContentType or Null) as Void {
        if (code == 200 && data instanceof Dictionary && _until == Inbox.until() && Inbox.active()) {
            var counts = Storage.getValue("counts");
            if (counts instanceof Array && counts.size()>0 && (counts[0] as Number)>=_started) {
                Background.exit(null);
                return;
            }
            var count = Inbox.update(data);
            if (count > 0 && !System.getDeviceSettings().doNotDisturb && Toybox has :Notifications) {
                var waiting = data["waiting"] as Number;
                var text = (count == 1 ? "1 update. " : count+" updates. ")+waiting+" waiting.";
                if (data["focus"] instanceof String) {
                    text = "Following · "+focusStatus(data["focus"] as String)+". "+waiting+" waiting.";
                }
                if (waiting>0 && data["waitProject"] instanceof String) {
                    text = (data["waitProject"] as String)+" needs you.";
                    if (waiting>1) { text += " "+waiting+" waiting."; }
                }
                try { Notifications.showNotification("Cairn",text,null); } catch (e) {}
            }
        }
        Background.exit(null);
    }
}

(:glance, :appGlance)
class CairnGlance extends WatchUi.GlanceView {
    function initialize() { GlanceView.initialize(); }

    function onUpdate(dc as Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE,Graphics.COLOR_BLACK);
        dc.clear();
        var counts = Storage.getValue("counts");
        var status = "Open to sync";
        var title = "CAIRN";
        var color = 0x85d7ff;
        if (counts instanceof Array && counts.size() >= 3) {
            var mins = (Time.now().value() - (counts[0] as Number))/60;
            if (mins >= 0 && mins < 15) {
                var running = counts[1] as Number;
                var waiting = counts[2] as Number;
                var unread = Storage.getValue("unread");
                var n = unread instanceof Dictionary ? unread.size() : 0;
                status = "Running "+running+"    Waiting "+waiting;
                if (n > 0) { status = n+" new    Waiting "+waiting; }
                if (counts.size()>3 && counts[3] instanceof String && (counts[3] as String).length()>0) {
                    status = "Following · "+focusStatus(counts[3] as String);
                    if (waiting>0) { status = waiting+" waiting"; }
                }
                title += mins == 0 ? "   now" : "   "+mins+"m ago";
                if (waiting > 0) { color = 0xffc367; }
            }
        }
        var x = dc.getWidth()/2;
        var y = dc.getHeight()/2;
        var dy = (dc.getFontHeight(Graphics.FONT_XTINY)+3)/2;
        if (dy<dc.getHeight()/7) { dy=dc.getHeight()/7; }
        dc.setColor(0xc4fc62,Graphics.COLOR_TRANSPARENT);
        dc.drawText(x,y-dy,Graphics.FONT_XTINY,title,Graphics.TEXT_JUSTIFY_CENTER|Graphics.TEXT_JUSTIFY_VCENTER);
        dc.setColor(color,Graphics.COLOR_TRANSPARENT);
        if (dc.getTextWidthInPixels(status,Graphics.FONT_XTINY)>dc.getWidth()-18) {
            if (counts instanceof Array && counts.size() >= 3 && status.find("Waiting ")!=null) {
                status = (counts[1] as Number)+" run  "+(counts[2] as Number)+" wait";
            } else { status = "Open Cairn"; }
        }
        dc.drawText(x,y+dy,Graphics.FONT_XTINY,status,Graphics.TEXT_JUSTIFY_CENTER|Graphics.TEXT_JUSTIFY_VCENTER);
    }
}
