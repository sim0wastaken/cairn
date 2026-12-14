import Toybox.Lang;
import Toybox.WatchUi;
import Toybox.Communications;
import Toybox.Graphics;
import Toybox.Timer;
import Toybox.Attention;
import Toybox.System;
import Toybox.Application.Storage;
import Toybox.Time;

enum Screen { SETUP, DEMO, HOME, FILTER, PROJECT, MODEL, THREADS, BRIEF, ACTIONS, MESSAGES, CHAT, LOADING, READING, REVIEW, CONFIRM, EDIT, QUICK, CENTER, ALERTS }
enum Intent { CHAT_START, CREATE, REPLY, SAVE }

class Face extends WatchUi.View {
    private var _connection as Connection = new Connection("watch");
    private var _dashboard as Dashboard = new Dashboard();
    private var _screen as Screen = HOME;
    private var _intent as Intent = CREATE;
    private var _index as Number = 0;
    private var _items as Array<Dictionary> = [];
    private var _projects as Array<String> = [];
    private var _writableProjects as Array<String> = [];
    private var _chatProject as String = "";
    private var _scope as String = "";
    private var _synced as String = "";
    private var _bodyFont as FontType = watchFont(31);
    private var _captionFont as FontType = watchFont(24);
    private var _project as String = "";
    private var _model as String = "";
    private var _running as Number = 0;
    private var _waiting as Number = 0;
    private var _total as Number = 0;
    private var _sync as String = "Connecting";
    private var _timer as Timer.Timer = new Timer.Timer();
    private var _visible as Boolean = false;
    private var _current as Number = 0;
    private var _messages as Array<Dictionary> = [];
    private var _message as Number = 0;
    private var _link as String = "";
    private var _writable as Boolean = false;
    private var _focus as String = "";
    private var _followed as Boolean = false;
    private var _direct as Boolean = false;
    private var _draft as String = "";
    private var _title as String = "";
    private var _text as String = "";
    private var _rows as Number = 6;
    private var _lines as Array<String> = [];
    private var _checkFailed as Boolean = false;
    private var _ticket as String = "";
    private var _op as String = "";
    private var _editor as Editor = new Editor();
    private var _chatReceipt as Boolean = false;
    private var _offset as Number = 0;
    private var _paging as Number = 0;
    private var _templates as Array<Dictionary> = [];
    private var _unread as Dictionary = {};
    private var _quickTitles as Array<String> = [];
    private var _note as String = "";
    private var _last as String = "";
    private var _quick as Array<String> = [];

    function initialize() {
        View.initialize();
        _note = draft("note");
        _last = draft("recovery");
    }

    private function draft(key as String) as String {
        var item = Storage.getValue(key);
        if (item instanceof Array && item.size()==2 && (item[0] as Number)>Time.now().value()) {
            return item[1] as String;
        }
        Storage.deleteValue(key);
        return "";
    }

    private function remember() as Void {
        if (_editor.value().length() == 0 || _intent == SAVE) { return; }
        _last = _editor.value();
        Storage.setValue("recovery",[Time.now().value()+86400,_last]);
    }

    function onShow() as Void {
        _visible = true;
        if (!_connection.ready()) {
            show(SETUP);
            if (_connection.pending()) { pair(); }
        } else if (_screen == HOME) { refresh(); }
    }

    private function pair() as Void {
        try { _connection.claim(method(:paired)); } catch (e) { paired(-1,null); }
        WatchUi.requestUpdate();
    }

    function paired(code as Number, data as Communications.ContentType or Null) as Void {
        _connection.complete(code,data);
        if (_connection.ready()) { show(HOME); }
        else { WatchUi.requestUpdate(); }
    }

    function onHide() as Void {
        _visible = false;
        if (_screen == EDIT || _screen == QUICK) { remember(); }
        _timer.stop();
    }

    function refresh() as Void {
        if (!_visible || _screen != HOME || _op.length() > 0) { return; }
        _timer.stop();
        var pending = Storage.getValue("pendingSend");
        if (pending instanceof Array && !_checkFailed) {
            if ((pending[1] as Number)>Time.now().value()) {
                request({"op"=>"receipt","ticket"=>pending[0] as String});
                return;
            }
            Storage.deleteValue("pendingSend");
        }
        _sync = "Syncing";
        if (_scope.length() == 0) { request({"op"=>"board"}); }
        else { request({"op"=>"board", "project"=>_scope}); }
    }

    private function show(screen as Screen) as Void {
        _timer.stop();
        _index = 0;
        _screen = screen;
        WatchUi.requestUpdate();
        if (screen == HOME) { refresh(); }
    }

    function swipeLeft() as Boolean {
        switch (_screen) {
            case BRIEF:
                select();
                return true;
            case PROJECT:
            case FILTER:
            case THREADS:
            case QUICK:
            case READING:
            case MESSAGES:
            case REVIEW:
                move(1);
                return true;
        }
        return false;
    }

    function swipeBack() as Boolean {
        return _screen == EDIT || back();
    }

    function back() as Boolean {
        switch (_screen) {
            case SETUP:
            case HOME: return false;
            case DEMO: show(SETUP); break;
            case LOADING: return true;
            case MODEL: show(_scope.length() == 0 && _writableProjects.size() > 1 ? PROJECT : HOME); break;
            case BRIEF:
            case ACTIONS: show(_direct ? HOME : THREADS); break;
            case FILTER: show(CENTER); break;
            case MESSAGES: show(ACTIONS); break;
            case QUICK: show(EDIT); break;
            case CHAT:
            case ALERTS: show(CENTER); break;
            case EDIT:
                if (_intent == SAVE) { show(CENTER); break; }
                remember();
                show(_intent == REPLY ? ACTIONS : (_intent == CREATE ? MODEL : CHAT));
                break;
            case CONFIRM:
            case REVIEW:
                _ticket = "";
                show(EDIT);
                break;
            default: show(HOME);
        }
        return true;
    }

    private function labels() as Array<String> {
        switch (_screen) {
            case CENTER:
                if (!(Toybox has :Notifications)) { return ["Projects","Watch draft","Quick chat"]; }
                return ["Projects",Inbox.active() ? "Mute alerts" : "Alerts","Watch draft","Quick chat"];
            case ALERTS: return ["Cancel","For 2 hours","For 8 hours"];
            case CHAT:
                if (Storage.getValue("lastChat") instanceof Dictionary) {
                    return ["Default model", "Opus 5.5", "GPT-6.2 Sol", "Last chat"];
                }
                return ["Default model", "Opus 5.5", "GPT-6.2 Sol"];
            case CONFIRM: return ["Cancel", "Send"];
            case MODEL: return ["Default model", "Opus 5.5", "GPT-6.2 Sol"];
        }
        return actionLabels(threadActions(_writable,_link.length()>0),_followed,"running".equals(_items[_current]["state"] as String));
    }

    private function count() as Number {
        switch (_screen) {
            case DEMO: return 3;
            case SETUP: return 1;
            case HOME: return 4;
            case FILTER: return _projects.size() + 1;
            case PROJECT: return _writableProjects.size();
            case QUICK: return _quick.size();
            case THREADS: return _items.size();
        }
        return labels().size();
    }

    function move(step as Number) as Void {
        if (_screen == LOADING) { return; }
        if (_screen == EDIT) {
            _editor.move(step);
        } else if (_screen == READING || _screen == REVIEW || _screen == MESSAGES || _screen == BRIEF) {
            var next = _index + step;
            if (next >= 0 && next * _rows < _lines.size()) { _index = next; }
            else if (_screen == MESSAGES && _message + step >= 0 && _message + step < _messages.size()) {
                message(_message + step);
            }
        } else {
            var n = count();
            if (_screen == THREADS) {
                var target = (_offset + _current + step + _total) % _total;
                if (target < _offset || target >= _offset+n) {
                    _paging = step;
                    var body = {"op"=>"board", "offset"=>target/10*10} as Dictionary<Object,Object>;
                    if (_scope.length() > 0) { body["project"] = _scope; }
                    request(body);
                } else { _current = target - _offset; }
            }
            else { _index = (_index + step + n) % n; }
        }
        WatchUi.requestUpdate();
    }

    function hold(x as Number, y as Number) as Boolean {
        if (_screen != EDIT) { return false; }
        _editor.enter(_editor.keyAt(x, y), true);
        return true;
    }

    function tap(x as Number, y as Number) as Void {
        switch (_screen) {
            case SETUP:
            case DEMO:
                if (y >= 298 && y < 376) { select(); }
                else if (_screen == DEMO) { move(x < 208 ? -1 : 1); }
                return;
            case LOADING: return;
            case EDIT:
                if (y < 58 && x >= 92 && x < 166) { back(); return; }
                if (y >= 58 && y < 106) {
                    if (x < 105 || x > 311) { _editor.move(x < 208 ? -1 : 1); }
                    return;
                }
                var key = _editor.keyAt(x, y);
                if (key.equals("OK")) { select(); }
                else if (key.equals("Shortcuts")) { shortcuts(); }
                else { _editor.enter(key, false); }
                return;
            case HOME:
                if (y < 105) { refresh(); return; }
                if (y < 219) { _index = 0; }
                else if (y < 296) { _index = x<208 ? 1 : 2; }
                else if (y<375 && x>=85 && x<=331) { _index = 3; }
                else { return; }
                select();
                return;
            case QUICK:
                if (quickList()) {
                    if (y >= 330) {
                        _index = (_index / 3 + 1) * 3;
                        if (_index >= count()) { _index = 0; }
                        WatchUi.requestUpdate();
                    } else if (x >= 47 && x <= 369 && y >= 100) {
                        var choice = _index / 3 * 3 + (y - 100) / PITCH;
                        if (choice < count()) { _index = choice; select(); }
                    }
                    return;
                }
                break;
            case PROJECT:
            case FILTER:
            case THREADS:
                if (x >= 96 && x <= 320 && y >= 88 && y < 300) { select(); return; }
                break;
            case BRIEF:
            case MESSAGES:
                if (y < 76) { show(ACTIONS); return; }
                break;
            case ACTIONS:
                if (y < 76) { loadThread(); return; }
            case CHAT:
            case CENTER:
            case ALERTS:
            case MODEL:
            case CONFIRM:
                var n = count();
                var top = menuTop(n);
                var pitch = menuPitch(n);
                if (y < top || y >= top + n * pitch || x < 47 || x > 369) { return; }
                _index = (y - top) / pitch;
                select();
                return;
        }
        if (y >= 300) { select(); }
        else { move(x < 208 ? -1 : 1); }
    }

    private function loadThread() as Void {
        var t = _items[_current];
        request({"op"=>"history", "project"=>t["project"] as String, "id"=>t["id"] as String});
    }

    private function openChat() as Void {
        var chat = Storage.getValue("lastChat");
        if (!(chat instanceof Dictionary)) { show(HOME); return; }
        _direct = true;
        _current = 0;
        _items = [chat] as Array<Dictionary>;
        loadThread();
    }

    function select() as Void {
        switch (_screen) {
            case SETUP:
                if (_connection.retry()) { pair(); }
                else if (!_connection.pending()) { show(DEMO); }
                break;
            case DEMO: if (_index==2) { show(SETUP); } else { move(1); } break;
            case HOME:
                if (_op.length() > 0) { break; }
                if (_index == 3) { show(CENTER); break; }
                if (_index == 0 && (_sync.length()>0 || _items.size()==0)) { refresh(); break; }
                if (_index == 2 && _sync.length()>0) { compose(SAVE); break; }
                if (_sync.length() > 0) { read(_sync, _text); break; }
                if (_index == 0) {
                    _current = priority(_items,_unread,_focus);
                    _direct = true;
                    loadThread();
                } else if (_index == 1) {
                    _current = 0;
                    _direct = false;
                    if (_items.size() > 0) { show(THREADS); }
                    else { read("No open threads", "Tap New to start a thread."); }
                } else if (_scope.length()>0 && _writableProjects.indexOf(_scope)==null) {
                    read("Read only", "Choose a local project enabled on your Mac, or open this thread on your phone.");
                } else if (_scope.length() == 0 && _writableProjects.size() > 1) { show(PROJECT); }
                else { _project = _scope.length()>0 ? _scope : _writableProjects[0]; show(MODEL); }
                break;
            case FILTER:
                _scope = _index == 0 ? "" : _projects[_index-1];
                _current = 0;
                _items = [];
                _running = 0;
                show(HOME);
                break;
            case PROJECT: _project = _writableProjects[_index]; show(MODEL); break;
            case MODEL:
            case CHAT:
                if (_index == 3) { openChat(); break; }
                _model = _index == 0 ? "default" : (_index == 1 ? "opus" : "sol");
                if (_screen == CHAT) { _project = _chatProject; }
                compose(_screen == CHAT ? CHAT_START : CREATE);
                break;
            case CENTER:
                if (_index == 0) {
                    if (_projects.size()>0) { show(FILTER); }
                    else { show(HOME); }
                }
                else if (_index == count()-2) { compose(SAVE); }
                else if (_index == count()-1) {
                    if (_chatProject.length()>0) { show(CHAT); }
                    else { read("Quick chat", "No chat workspace. Refresh the project list on your Mac."); }
                }
                else if (Inbox.active()) { Inbox.stop(); show(CENTER); }
                else { show(ALERTS); }
                break;
            case ALERTS:
                if (_index == 0) { show(CENTER); }
                else if (Inbox.start(_index == 1 ? 2 : 8)) { show(HOME); }
                else { read("Alerts","Garmin could not start alerts. Try again later."); }
                break;
            case THREADS: loadThread(); break;
            case EDIT:
                if (_intent == SAVE && (_editor.value().length() > 0 || _note.length() > 0)) {
                    _note = _editor.value();
                    if (_note.length() == 0) { Storage.deleteValue("note"); }
                    else { Storage.setValue("note",[Time.now().value()+86400,_note]); }
                    read("Watch draft",_note.length()==0 ? "Draft cleared." : "Saved for 24 hours. Find it under Shortcuts.");
                } else if (_editor.value().length() == 0) { shortcuts(); }
                else { submit(_editor.value()); }
                break;
            case QUICK:
                var choice = _quick[_index];
                var picker = _index == _quick.size()-1;
                show(EDIT);
                if (WatchUi has :TextPicker && picker) {
                    WatchUi.pushView(new WatchUi.TextPicker(_editor.value()), new GarminKeyboard(_editor), WatchUi.SLIDE_UP);
                } else { _editor.replace(choice); }
                break;

            case ACTIONS:
                var action = threadActions(_writable,_link.length()>0)[_index];
                if (action == READ_MESSAGES) {
                    if (_messages.size() == 0) { read("Cairn", "No recent messages."); }
                    else { message(0); }
                } else if (action == OPEN_PHONE && _link.length() > 0) {
                    openPhone();
                } else if (action == TOGGLE_FOLLOW) {
                    var target = _items[_current];
                    request({"op"=>"follow","id"=>target["id"] as String,
                        "project"=>target["project"] as String,"enabled"=>!_followed});
                } else if (action == WRITE_REPLY && _writable) { compose(REPLY); }
                break;
            case BRIEF:
            case REVIEW:
            case READING:
            case MESSAGES:
                if (_lines.size() == 0) { break; }
                if ((_index + 1) * _rows < _lines.size()) { move(1); }
                else if (_screen == BRIEF) {
                    if (handoff()) { openPhone(); }
                    else { show(ACTIONS); }
                }
                else if (_screen == REVIEW) { show(CONFIRM); }
                else if (_screen == MESSAGES) {
                    if (_message + 1 < _messages.size()) { message(_message + 1); }
                    else { show(ACTIONS); }
                } else if (_chatReceipt) { openChat(); }
                else { show(HOME); }
                break;
            case CONFIRM:
                if (_index == 0) { _ticket = ""; show(HOME); }
                else {
                    _checkFailed = false;
                    Storage.setValue("pendingSend",[_ticket,Time.now().value()+900]);
                    request({"op"=>"send", "ticket"=>_ticket});
                }
                break;
        }
    }

    private function handoff() as Boolean {
        return _link.length()>0 && "waiting".equals(_items[_current]["state"] as String?);
    }

    private function openPhone() as Void {
        try {
            Communications.openWebPage(_link, null, null);
            read("Open on phone", "Tap the Garmin Connect notification to open this thread.");
        } catch (e) { read("Open on phone", "Connect your phone via Bluetooth."); }
    }

    private function compose(intent as Intent) as Void {
        _intent = intent;
        _editor.replace(intent == SAVE ? _note : "");
        show(EDIT);
    }

    private function addQuick(title as String, value as String) as Void {
        _quickTitles.add(title);
        _quick.add(value);
    }

    private function quickList() as Boolean {
        return _intent != SAVE;
    }

    private function shortcuts() as Void {
        _quick = [] as Array<String>;
        _quickTitles = [] as Array<String>;
        if (_draft.length() > 0) { addQuick("Phone draft",_draft); }
        if (_intent != SAVE && _note.length() > 0) { addQuick("Watch draft",_note); }
        if (_last.length() > 0 && !_last.equals(_draft) && !_last.equals(_note)) { addQuick("Resume draft",_last); }
        if (_intent == REPLY || _intent == CREATE) {
            for (var i = 0; i < _templates.size(); ++i) {
                addQuick(_templates[i]["title"] as String,_templates[i]["text"] as String);
            }
            if (_intent == REPLY) { addQuick("Status","What shipped, what is blocked, and what needs my input? Keep it short."); }
            else { addQuick("New","Build and test "); }
        } else if (_intent == CHAT_START) {
            addQuick("Explain", "Explain in three short lines: ");
            addQuick("Decide", "Give me your pick and the tradeoff: ");
            addQuick("Draft", "Write a short reply to ");
        }
        if (WatchUi has :TextPicker) { addQuick("Garmin keyboard","Garmin keyboard"); }
        if (_quick.size()==0) { read("Draft","Send a draft from your phone first."); return; }
        show(QUICK);
    }

    private function submit(text as String) as Void {
        remember();
        if (_intent == CREATE || _intent == CHAT_START) { request({"op"=>"new","project"=>_project,"model"=>_model,"text"=>text}); }
        else if (_intent == REPLY) {
            var t = _items[_current];
            request({"op"=>"reply","id"=>t["id"] as String,"project"=>t["project"] as String,
                "revision"=>t["revision"] as String,"text"=>text});
        }
    }

    private function request(body as Dictionary<Object, Object>) as Void {
        if (_op.length() > 0) { return; }
        _op = body["op"] as String;
        if (!_op.equals("board") || _paging != 0) {
            _title = _op.equals("send") ? "Sending" : (_op.equals("receipt") ? "Checking" : "Cairn");
            show(LOADING);
        } else { WatchUi.requestUpdate(); }
        try { transmit(body); } catch (e) { received(-1,null); }
    }

    function transmit(body as Dictionary<Object, Object>) as Void {
        Communications.makeWebRequest(_connection.endpoint, body, {
            :method => Communications.HTTP_REQUEST_METHOD_POST,
            :headers => {"Content-Type" => Communications.REQUEST_CONTENT_TYPE_JSON, "Authorization" => _connection.auth},
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
        }, method(:received));
    }

    private function read(title as String, text as String) as Void {
        _title = title;
        _text = text;
        _lines = [];
        show(READING);
    }

    private function message(num as Number) as Void {
        _message = num;
        var msg = _messages[num];
        _title = "user".equals(msg["role"] as String) ? "You" : "Agent";
        _text = msg["text"] as String;
        _lines = [];
        show(MESSAGES);
    }

    function received(code as Number, data as Communications.ContentType or Null) as Void {
        var op = _op;
        _op = "";
        if (op.equals("board") && _paging == 0 && _screen != HOME) { return; }
        _ticket = "";
        _chatReceipt = false;
        if (op.equals("receipt") || op.equals("send")) {
            if (code == 200 && data instanceof Dictionary && data["pending"]==true) {
                _checkFailed = true;
            } else if (code == 200 && data instanceof Dictionary && data.hasKey("title")) {
                Storage.deleteValue("pendingSend");
            } else if (op.equals("receipt")) { _checkFailed = true; }
        }
        if (code != 200 || !(data instanceof Dictionary)) {
            _title = "Error " + code;
            switch (code) {
                case 400: _text = "Use one line of up to 500 characters."; break;
                case 401: _text = AUTH.length()>0 ? "Key mismatch. Reinstall from your Mac." : "Pair again with a new code from your Mac."; break;
                case 403: _text = "Phone blocked. Check the Tailscale settings on your Mac."; break;
                case 429: _text = "Try again in a minute."; break;
                default:
                    _text = op.equals("send") ? "No signal. Return home to check delivery. Cairn will never resend." :
                        op.equals("receipt") ? "Check the thread on your phone before sending again." :
                        "Open Garmin Connect. Check Tailscale and make sure your Mac is awake.";
            }
        } else if (data.hasKey("items")) {
            _checkFailed = false;
            var changed = _scope.length()==0 ? Inbox.update(data) : 0;
            _unread = Inbox.saved("unread");
            _focus = data["focusKey"] instanceof String ? data["focusKey"] as String : "";
            _offset = data.hasKey("offset") ? data["offset"] as Number : 0;
            if (data.hasKey("quick")) { _templates = data["quick"] as Array<Dictionary>; }
            if (_scope.length()==0) { _projects = data["projects"] as Array<String>; }
            _writableProjects = data.hasKey("writableProjects") ? data["writableProjects"] as Array<String> : _projects;
            _chatProject = data.hasKey("chatProject") ? data["chatProject"] as String : "";
            var clock = System.getClockTime();
            _synced = data["partial"]==true ? "Partial sync" : clock.hour.format("%02d")+":"+clock.min.format("%02d");
            _items = data["items"] as Array<Dictionary>;
            _total = data["total"] as Number;
            _running = data["running"] as Number;
            _waiting = data["waiting"] as Number;
            _draft = data["draft"] as String;
            _sync = "";
            _current = _paging < 0 && _items.size()>0 ? _items.size()-1 : 0;
            if (_paging != 0) {
                _paging = 0;
                show(_items.size() > 0 ? THREADS : HOME);
                return;
            }
            if (_screen == HOME && _visible) {
                if (changed > 0
                    && Attention has :vibrate && !System.getDeviceSettings().doNotDisturb) {
                    Attention.vibrate([new Attention.VibeProfile(50,90)]);
                }
                _timer.start(method(:refresh), 30000, false);
            }
            WatchUi.requestUpdate();
            return;
        } else if (data.hasKey("detail")) {
            _items[_current] = data["detail"] as Dictionary;
            var detail = _items[_current];
            if (detail.hasKey("key") && detail.hasKey("stamp")) {
                Inbox.opened(detail["key"] as String,detail["stamp"] as String);
                _unread = Inbox.saved("unread");
            }
            _messages = data["messages"] as Array<Dictionary>;
            _link = data["link"] as String;
            _writable = data["writable"] as Boolean;
            _followed = data["followed"] instanceof Boolean ? data["followed"] as Boolean : false;
            _draft = data["draft"] as String;
            if ("waiting".equals(detail["state"] as String?)) {
                _title = "Needs you";
                _text = "Open this thread on your phone to see the request.";
                for (var i=0; i<_messages.size(); ++i) {
                    if ("assistant".equals(_messages[i]["role"] as String?)) {
                        _title = "Latest from agent";
                        _text = _messages[i]["text"] as String;
                        break;
                    }
                }
                _lines = [];
                show(BRIEF);
                return;
            }
            if (_direct && _messages.size()>0) {
                _text = _messages[0]["text"] as String;
                _lines = [];
                _title = "user".equals(_messages[0]["role"] as String?) ? "You" : detail["project"] as String;
                show(BRIEF);
                return;
            }
            show(ACTIONS);
            return;
        } else {
            _title = data["title"] as String;
            _text = data["text"] as String;
            if (data.hasKey("ticket")) { _ticket = data["ticket"] as String; }
        }
        if (op.equals("board")) {
            if (_title.equals("Project missing")) { _scope = ""; }
            if (_paging != 0) { _paging = 0; read(_title,_text); return; }
            _sync = "Retry";
            _running = 0;
            _waiting = 0;
            _total = 0;
            if (_screen == HOME && _visible) { _timer.start(method(:refresh), 30000, false); }
            WatchUi.requestUpdate();
        } else if (_ticket.length() > 0) { _lines = []; show(REVIEW); }
        else {
            if (data instanceof Dictionary && data["pending"]==true && op.equals("receipt")) {
                show(HOME);
                return;
            }
            if ((op.equals("send") || op.equals("receipt")) && data instanceof Dictionary && data["delivered"] == true) {
                _last = "";
                Storage.deleteValue("recovery");
                if (op.equals("send") && _intent == CHAT_START && data["opened"] instanceof Dictionary) {
                    Storage.setValue("lastChat",data["opened"] as Storage.ValueType);
                    _chatReceipt = true;
                    _title = "Chat started";
                }
            }
            read(_title, _text);
        }
    }

    public var bounds as Viewport = screenBounds();

    function onUpdate(raw as Dc) as Void {
        raw.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        raw.clear();
        var dc = new Canvas(raw,bounds);
        switch (_screen) {
            case SETUP:
                setupCard(dc,_connection);
                break;
            case DEMO:
                demoCard(dc,_index);
                break;
            case HOME:
                var top = _items.size()>0 ? _items[priority(_items,_unread,_focus)] : null;
                _dashboard.sync = _sync;
                _dashboard.synced = _synced;
                _dashboard.total = _total;
                _dashboard.running = _running;
                _dashboard.waiting = _waiting;
                _dashboard.draw(dc,_index,
                    _draft.length()>0 || _note.length()>0 || _last.length()>0,Inbox.active(),_scope,top,
                    top!=null && _focus.equals(top["key"] as String?),top!=null && top.hasKey("key") && _unread.hasKey(top["key"]));
                break;
            case EDIT:
                _editor.draw(dc, _intent == SAVE ? "Draft" : _intent == CREATE ? "New" : (_intent == REPLY ? "Reply" :
                    "Chat"), _draft.length() > 0);
                break;
            case QUICK:
                if (quickList()) {
                    quickRows(dc, _quickTitles, _index);
                    break;
                }
                pickerCard(dc, fit(dc,_quickTitles[_index],Graphics.FONT_TINY,274), _quick[_index], _index, count());
                break;
            case FILTER:
                pickerCard(dc, "Filter", _index == 0 ? "All projects" : _projects[_index - 1], _index, count());
                break;
            case PROJECT: pickerCard(dc, "Project", _writableProjects[_index], _index, count()); break;
            case LOADING:
                peak(dc, 208, 155);
                center(dc, 226, Graphics.FONT_MEDIUM, _title, LIME);
                break;
            case THREADS: threadCard(dc, _items[_current], _offset+_current, _total,
                _items[_current].hasKey("key") && _unread.hasKey(_items[_current]["key"])); break;
            case BRIEF:
            case MESSAGES:
            case READING:
            case REVIEW:
                if (_lines.size()==0) {
                    _rows = readerRows(dc.getFontHeight(_bodyFont));
                    _lines = wrapAt(dc, _text, _bodyFont, 316);
                }
                var last = "Done";
                if (_screen == BRIEF) {
                    last = handoff() ? "Open phone" : "Actions";
                    if (handoff() && _lines.size()>_rows) {
                        _lines = _lines.slice(0,_rows) as Array<String>;
                        _lines[_rows-1] = fit(dc,_lines[_rows-1]+"...",_bodyFont,316);
                    }
                }
                else if (_screen == MESSAGES) { last = _message+1 < _messages.size() ? "Earlier" : "Actions"; }
                else if (_screen == REVIEW) { last = "Review"; }
                else if (_chatReceipt) { last = "Open chat"; }
                page(dc, _title, _lines, _index, last, _bodyFont, _captionFont);
                break;
            case ACTIONS: menu(dc, labels(), _index, _items[_current]["project"] as String,
                stateLabel(_items[_current]["state"] as String)); break;
            case CENTER: menu(dc,labels(),_index,"More", Inbox.active() ? ((Inbox.until()-Time.now().value()+59)/60)+" min" : (_scope.length()>0 ? _scope : "All projects")); break;
            case ALERTS: menu(dc,labels(),_index,"Alerts","Every 5 min"); break;
            case CHAT: menu(dc, labels(), _index, "Quick chat", _chatProject.equals("scratch") ? "No project" : _chatProject); break;
            case MODEL: menu(dc, labels(), _index, _project, "New thread"); break;
            case CONFIRM: menu(dc, labels(), _index, "Send this?", "Cairn"); break;
        }
    }
}
