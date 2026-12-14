import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Time;
import Toybox.Application.Storage;

// Questions outrank a followed thread. Otherwise prefer an unread result on the current page.
function priority(items as Array<Dictionary>, unread as Dictionary, focus as String) as Number {
    var selected = 0;
    var best = 0;
    for (var i = 0; i < items.size(); ++i) {
        var t = items[i];
        var rank = 0;
        if ("waiting".equals(t["state"] as String?)) { rank = 3; }
        else if (focus.length()>0 && focus.equals(t["key"] as String?)) { rank = 2; }
        else if (t.hasKey("key") && unread.hasKey(t["key"])) { rank = 1; }
        if (rank > best) { best = rank; selected = i; }
    }
    return selected;
}

function homeButton(dc as Canvas, x as Number, y as Number, w as Number, text as String,
        active as Boolean, marked as Boolean) as Void {
    dc.setColor(active ? LIME : SLATE,Graphics.COLOR_TRANSPARENT);
    dc.fillRoundedRectangle(x-w/2,y-31,w,62,31);
    dc.setColor(active ? INK : SNOW,Graphics.COLOR_TRANSPARENT);
    dc.drawText(x,y,Graphics.FONT_XTINY,fit(dc,text,Graphics.FONT_XTINY,w-22),
        Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    if (marked) {
        dc.setColor(active ? INK : AMBER,Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x+w/2-18,y,4);
    }
}

class Dashboard {
    private var homeMeta as FontType = watchFont(22);
    private var homeTitle as FontType = watchFont(28);

    public var total as Number = 0;
    public var running as Number = 0;
    public var waiting as Number = 0;
    public var sync as String = "";
    public var synced as String = "";

    function draw(dc as Canvas, index as Number, draft as Boolean, active as Boolean,
            scope as String, item as Dictionary?, followed as Boolean, unread as Boolean) as Void {
        var offline = sync.equals("Retry");
        var live = sync.length() == 0;
        var partial = synced.equals("Partial sync");
        var word = live ? (partial ? synced : "Synced "+synced) : "CAIRN";
        var left = (416 - dc.getTextWidthInPixels(word,homeMeta) - 48)/2;
        summit(dc,left+19,50,1);
        dc.setColor(live && partial ? AMBER : SNOW,Graphics.COLOR_TRANSPARENT);
        dc.drawText(left+46,41,homeMeta,word,Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        if (live) { readout(dc,80,running,waiting,partial); }
        else { center(dc,80,Graphics.FONT_XTINY,offline ? "Offline" : sync, offline ? AMBER : SKY); }

        var first = "Cairn";
        var second = "Getting the latest";
        var tone = SKY;
        if (offline) {
            first = "Retry";
            second = "Check your phone";
            tone = AMBER;
            var counts = Storage.getValue("counts");
            if (scope.length()==0 && counts instanceof Array && counts.size()>=3) {
                var elapsed = Time.now().value() - (counts[0] as Number);
                if (elapsed>=0 && elapsed<900) {
                    second = (counts[1] as Number)+" / "+(counts[2] as Number)+"   "+age(counts[0] as Number);
                }
            }
        } else if (live && item != null) {
            var state = item["state"] as String;
            var caution = state.equals("waiting") || state.equals("stopped");
            tone = caution ? AMBER : LIME;
            var label = state.equals("waiting") ? "Needs you" : stateLabel(state);
            if (unread && state.equals("ready")) { label = "New reply"; }
            first = (followed ? "* " : "") + label + "  /  " + (item["project"] as String);
            second = item["name"] as String;
        } else if (live) {
            first = partial ? "Missing projects" : "No open threads";
            second = "Refresh";
        }
        var selected = index==0;
        dc.setColor(selected ? tone : SLATE,Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(30,109,356,104,35);
        var lines = wrapAt(dc,second,homeTitle,318);
        var split = lines.size()>1;
        center(dc,split ? 130 : 139,homeMeta,fit(dc,first,homeMeta,292),selected ? INK : tone);
        center(dc,split ? 160 : 178,homeTitle,lines[0],selected ? INK : SNOW);
        if (split) {
            var line = lines.size()>2 ? fit(dc,lines[1]+"...",homeTitle,306) : lines[1];
            center(dc,190,homeTitle,line,selected ? INK : SNOW);
        }

        homeButton(dc,117,256,172,offline ? "Details" : (live && !partial ? "Threads "+total : "Threads"),index==1,false);
        homeButton(dc,299,256,172,offline ? "Draft" : "+ New",index==2,draft);
        homeButton(dc,208,332,236,scope.length()>0 ? scope : "More",index==3,active);
    }
}

enum ThreadAction { READ_MESSAGES, OPEN_PHONE, TOGGLE_FOLLOW, WRITE_REPLY }

function threadActions(writable as Boolean, phone as Boolean) as Array<ThreadAction> {
    var actions = [] as Array<ThreadAction>;
    if (phone && !writable) { actions.add(OPEN_PHONE); }
    actions.add(READ_MESSAGES);
    if (phone && writable) { actions.add(OPEN_PHONE); }
    actions.add(TOGGLE_FOLLOW);
    if (writable) { actions.add(WRITE_REPLY); }
    return actions;
}

function actionLabels(actions as Array<ThreadAction>, followed as Boolean, running as Boolean) as Array<String> {
    var labels = [] as Array<String>;
    for (var i=0; i<actions.size(); ++i) {
        switch (actions[i]) {
            case READ_MESSAGES: labels.add("Messages"); break;
            case OPEN_PHONE: labels.add("Open on phone"); break;
            case TOGGLE_FOLLOW: labels.add(followed ? "Unfollow" : "Follow 8h"); break;
            case WRITE_REPLY: labels.add(running ? "Queue reply" : "Reply"); break;
        }
    }
    return labels;
}

function setupCard(dc as Canvas, connection as Connection) as Void {
    peak(dc,208,69);
    center(dc,125,Graphics.FONT_SMALL,"Cairn",SNOW);
    if (connection.pending()) {
        center(dc,220,Graphics.FONT_TINY,"Pairing with your Mac",SKY);
        return;
    }
    var error = connection.problem;
    center(dc,183,Graphics.FONT_TINY,error.length()>0 ? error : "Pair in Connect IQ",error.length()>0 ? AMBER : SKY);
    center(dc,227,Graphics.FONT_XTINY,"Paste your Mac code in",SNOW);
    center(dc,261,Graphics.FONT_XTINY,"Settings and reopen.",SNOW);
    footerButton(dc,connection.retry() ? "Retry" : "Try demo");
}

function demoCard(dc as Canvas, step as Number) as Void {
    var waiting = step==1;
    var ready = step==2;
    center(dc,50,Graphics.FONT_XTINY,"DEMO   "+(step+1)+" / 3",SKY);
    readout(dc,101,ready ? 0 : 1,waiting ? 1 : 0,false);
    dc.setColor(waiting ? AMBER : LIME,Graphics.COLOR_TRANSPARENT);
    dc.fillRoundedRectangle(33,142,350,120,32);
    center(dc,178,Graphics.FONT_XTINY,waiting ? "Needs you  /  API" : "Following  /  Mail",INK);
    center(dc,224,Graphics.FONT_TINY,waiting ? "Keep the old URL?" : (ready ? "Fix ready to review" : "Testing retries"),INK);
    footerButton(dc,ready ? "Pair watch" : "Next lift");
}
