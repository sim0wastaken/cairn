import Toybox.Lang;
import Toybox.Test;
(:background) const ENDPOINT = "https://example.invalid/";
(:background) const AUTH = "offline";

(:test)
function cursor(logger as Test.Logger) as Boolean {
    var e = new Editor();
    e.replace("cco");
    e.move(-1);
    e.enter("<", false);
    e.enter("a",true);
    Test.assertEqual(e.value(), "cào");
    e.move(1);
    e.enter("space",false);
    e.enter("^",false);
    e.enter("s",false);
    e.enter("123",false);
    e.enter(e.keyAt(83,135),false);
    Test.assertEqual(e.value(),"cào S2");
    e.enter("<",true);
    Test.assertEqual(e.value(),"cào ");
    return true;
}

(:test)
function layout(logger as Test.Logger) as Boolean {
    var e = new Editor();
    Test.assertEqual(e.keyAt(46,132), "q");
    Test.assertEqual(e.keyAt(368,123), "p");
    Test.assertEqual(e.keyAt(325,293), "OK");
    Test.assertEqual(e.keyAt(167,299), "space");
    Test.assertEqual(e.keyAt(203,352), "Shortcuts");
    Test.assertEqual(e.keyAt(1,306), "");
    Test.assertEqual(e.keyAt(188,96), "");
    return true;
}

(:test)
function limits(logger as Test.Logger) as Boolean {
    var e = new Editor();
    e.enter("<",true);
    e.move(-1);
    Test.assertEqual(e.value(),"");
    var text = "";
    for (var i=0; i<50; i++) { text += "1234567890"; }
    e.replace(text);
    e.enter("a",false);
    Test.assertEqual(e.value(),text);
    return true;
}

import Toybox.Graphics;

function testSurface() as Graphics.BufferedBitmap {
    if (Graphics has :createBufferedBitmap) {
        var bitmap = Graphics.createBufferedBitmap({:width=>16,:height=>16});
        if (bitmap has :get) { return bitmap.get() as Graphics.BufferedBitmap; }
    }
    return new Graphics.BufferedBitmap({:width=>16,:height=>16});
}

(:test)
function physicalTargets(logger as Test.Logger) as Boolean {
    var editor = new Editor();
    var sizes = [[208,208],[218,218],[240,240],[260,260],[280,280],[320,360],[360,360],
                 [390,390],[416,416],[448,486],[454,454],[466,466]];
    for (var i=0; i<sizes.size(); ++i) {
        var v = new Viewport(sizes[i][0],sizes[i][1]);
        Test.assert(!v.contains(-1,v.top));
        Test.assert(!v.contains(0,v.top+v.side));
        Test.assertEqual(editor.keyAt(v.localX(v.left+v.px(46)),v.localY(v.top+v.px(132))),"q");
        Test.assertEqual(editor.keyAt(v.localX(v.left+v.px(326)),v.localY(v.top+v.px(292))),"OK");
        Test.assert(v.localY(v.top+v.px(312))>=menuTop(2)+menuPitch(2)*2);
    }
    return true;
}

class LocalFace extends Face {
    public var calls as Array<Dictionary> = [];
    function initialize() { Face.initialize(); }
    function transmit(body as Dictionary<Object, Object>) as Void {
        calls.add(body);
    }
}

(:test)
function reviewNewThread(logger as Test.Logger) as Boolean {
    var face = new LocalFace();
    face.onShow();
    Test.assertEqual(face.calls[0]["op"] as String, "board");
    face.received(200, {"projects"=>["alpha", "beta"], "items"=>[], "draft"=>"", "total"=>0, "running"=>0, "waiting"=>0});
    face.tap(294,255);
    face.move(1);
    face.select();
    face.tap(200,283);
    face.tap(46,132);
    face.tap(323,293);
    Test.assertEqual(face.calls[1]["op"] as String, "new");
    Test.assertEqual(face.calls[1]["project"] as String, "beta");
    Test.assertEqual(face.calls[1]["model"] as String, "sol");
    Test.assertEqual(face.calls[1]["text"] as String, "q");
    face.received(200, {"title"=>"New thread", "ticket"=>"single", "text"=>"beta\nSol\nFull\naccess\nPrompt\ntext\nq"});
    var bitmap = testSurface();
    face.onUpdate(bitmap.getDc());
    face.tap(200,340);
    face.tap(232,250);
    Test.assertEqual(face.calls.size(), 2);
    face.tap(200,340);
    face.tap(200,340);
    Test.assertEqual(face.calls.size(), 2);
    face.tap(200,250);
    face.tap(200,250);
    Test.assertEqual(face.calls.size(), 3);
    Test.assertEqual(face.calls[2]["op"] as String,"send");
    Test.assertEqual(face.calls[2]["ticket"] as String,"single");
    face.received(-1,null);
    face.onHide();
    face = new LocalFace();
    face.onShow();
    Test.assertEqual(face.calls[0]["op"] as String,"receipt");
    Test.assertEqual(face.calls[0]["ticket"] as String,"single");
    face.received(200,{"pending"=>true,"title"=>"Still sending","text"=>"Checking."});
    Test.assert(Toybox.Application.Storage.getValue("pendingSend")!=null);
    Test.assertEqual(face.calls[1]["op"] as String,"board");
    face.received(200,{"items"=>[],"projects"=>["alpha"],"draft"=>"","total"=>0,"running"=>0,"waiting"=>0});
    face.refresh();
    Test.assertEqual(face.calls[2]["op"] as String,"receipt");
    face.received(200,{"delivered"=>true,"title"=>"Sent","text"=>"Confirmed."});
    Test.assert(Toybox.Application.Storage.getValue("pendingSend")==null);
    face.back();
    Test.assertEqual(face.calls[3]["op"] as String,"board");
    face.onHide();
    return true;
}

(:test)
function changesOnly(logger as Test.Logger) as Boolean {
    var current = {"a"=>"r1","b"=>"d2","c"=>"w3"};
    Test.assertEqual(Inbox.compare({},current,{}).size(),0);
    var next = {"a"=>"d1","b"=>"d4","c"=>"w3","new"=>"d1"};
    var unread = Inbox.compare(current,next,{});
    Test.assertEqual(unread.size(),2);
    Test.assertEqual(unread["a"] as String,"d1");
    Test.assertEqual(unread["b"] as String,"d4");
    Test.assertEqual(Inbox.compare(next,next,unread).size(),2);
    Test.assertEqual(Inbox.compare(next,{"a"=>"r5","b"=>"d4"},unread).size(),1);
    return true;
}

(:test)
function offlineDraft(logger as Test.Logger) as Boolean {
    var face = new LocalFace();
    face.onShow();
    face.received(-1,null);
    face.tap(294,255);
    face.tap(46,132);
    face.tap(323,293);
    Test.assertEqual(face.calls.size(),1);
    face.onHide();
    face = new LocalFace();
    face.onShow();
    face.received(200, {"projects"=>["alpha"],"items"=>[],"draft"=>"","total"=>0,"running"=>0,"waiting"=>0});
    face.tap(294,255);
    face.tap(200,151);
    face.select();
    face.select();
    face.select();
    Test.assertEqual(face.calls.size(),2);
    Test.assertEqual(face.calls[1]["op"] as String,"new");
    Test.assertEqual(face.calls[1]["text"] as String,"q");
    Toybox.Application.Storage.deleteValue("note");
    Toybox.Application.Storage.deleteValue("recovery");
    face.onHide();
    return true;
}

(:test)
function threadPages(logger as Test.Logger) as Boolean {
    var face = new LocalFace();
    face.onShow();
    var items = [] as Array<Dictionary>;
    for (var i=0; i<10; ++i) { items.add({"id"=>i.toString(),"project"=>"alpha"}); }
    face.received(200, {"projects"=>["alpha"],"items"=>items,"draft"=>"","total"=>13,"running"=>0,"waiting"=>0});
    face.tap(105,256);
    face.move(-1);
    Test.assertEqual(face.calls[1]["offset"] as Number,10);
    face.received(200, {"projects"=>["alpha"],"items"=>[{"id"=>"a"},{"id"=>"b"},{"id"=>"c","project"=>"alpha"}],
        "draft"=>"","total"=>13,"offset"=>10,"running"=>0,"waiting"=>0});
    face.select();
    Test.assertEqual(face.calls[2]["id"] as String,"c");
    face.onHide();
    return true;
}

(:test)
function touchQuickAndCursor(logger as Test.Logger) as Boolean {
    Toybox.Application.Storage.deleteValue("note");
    Toybox.Application.Storage.deleteValue("recovery");
    var face = new LocalFace();
    face.onShow();
    face.received(200, {"projects"=>["alpha","beta"],"items"=>[],"draft"=>"Altro","total"=>0,
        "running"=>0,"waiting"=>0,"quick"=>[{"title"=>"Prima","text"=>"Uno"},
        {"title"=>"Seconda","text"=>"Due"},{"title"=>"Terza","text"=>"Tre"}]});
    face.tap(294,255);
    face.swipeLeft();
    face.tap(208,182);
    face.tap(200,155);
    face.tap(208,350);
    face.tap(208,350);
    face.tap(208,130);
    Test.assertEqual(face.calls.size(),1);
    face.tap(80,78);
    face.tap(46,132);
    face.tap(333,80);
    face.tap(46,132);
    face.tap(325,293);
    Test.assertEqual(face.calls.size(),2);
    Test.assertEqual(face.calls[1]["op"] as String,"new");
    Test.assertEqual(face.calls[1]["project"] as String,"beta");
    Test.assertEqual(face.calls[1]["text"] as String,"Trqeq");
    face.onHide();
    Toybox.Application.Storage.deleteValue("recovery");
    return true;
}

(:test)
function focusSelection(logger as Test.Logger) as Boolean {
    var items = [{"key"=>"ongoing","state"=>"running"},{"key"=>"update","state"=>"ready"},
        {"key"=>"followed","state"=>"ready"}] as Array<Dictionary>;
    var unread = {"update"=>"d1"};
    Test.assertEqual(priority(items,unread,""),1);
    Test.assertEqual(priority(items,unread,"followed"),2);
    items.add({"key"=>"ask","state"=>"waiting"});
    Test.assertEqual(priority(items,unread,"followed"),3);
    return true;
}

(:test)
function followFromHome(logger as Test.Logger) as Boolean {
    var face = new LocalFace();
    face.onShow();
    var card = {"id"=>"focus-id","key"=>"tracked","state"=>"ready","project"=>"alpha","name"=>"Target"};
    face.received(200, {"projects"=>["alpha"],"draft"=>"","items"=>[{"id"=>"other"},card],
        "total"=>2,"running"=>0,"waiting"=>0,"focusKey"=>"tracked"});
    var bitmap = testSurface();
    face.onUpdate(bitmap.getDc());
    face.select();
    Test.assertEqual(face.calls[1]["op"] as String,"history");
    Test.assertEqual(face.calls[1]["id"] as String,"focus-id");
    face.received(200,{"detail"=>card,"messages"=>[{"role"=>"assistant","text"=>"Done."}],
        "link"=>"https://example.invalid/","draft"=>"","writable"=>true,"followed"=>true});
    face.onUpdate(bitmap.getDc());
    face.select();
    face.onUpdate(bitmap.getDc());
    face.tap(210,242);
    Test.assertEqual(face.calls.size(),3);
    Test.assertEqual(face.calls[2]["op"] as String,"follow");
    Test.assertEqual(face.calls[2]["enabled"] as Boolean,false);
    face.onHide();
    return true;
}

(:test)
function quietFollow(logger as Test.Logger) as Boolean {
    var data = {"focusKey"=>"a","focus"=>"running","running"=>2,"waiting"=>0,
        "states"=>{"a"=>"r1","b"=>"r2","c"=>"r3"}};
    var states = data["states"] as Dictionary;
    Inbox.update(data);
    var partial = {"partial"=>true,"states"=>{"b"=>"d2"}};
    Test.assertEqual(Inbox.update(partial),0);
    Test.assert(Inbox.saved("states").hasKey("a"));
    states["b"] = "d2";
    Test.assertEqual(Inbox.update(data),0);
    Test.assert(Inbox.saved("unread").hasKey("b"));
    states["c"] = "w3";
    Test.assertEqual(Inbox.update(data),1);
    states["new"] = "w4";
    Test.assertEqual(Inbox.update(data),1);
    states["a"] = "d1";
    Test.assertEqual(Inbox.update(data),1);
    Test.assertEqual(Inbox.update(data),0);
    return true;
}

(:test)
function chatSession(logger as Test.Logger) as Boolean {
    Toybox.Application.Storage.deleteValue("lastChat");
    var bitmap = testSurface();
    var board = {"projects"=>["alpha","beta"],"writableProjects"=>["alpha"],"chatProject"=>"scratch",
        "draft"=>"","items"=>[],"total"=>0,"running"=>0,"waiting"=>0};
    var face = new LocalFace();
    face.onShow();
    face.received(200,board);
    face.tap(208,332);
    face.tap(208,300);
    face.select();
    face.tap(46,132);
    face.tap(323,293);
    Test.assertEqual(face.calls[1]["op"] as String,"new");
    Test.assertEqual(face.calls[1]["model"] as String,"default");
    Test.assertEqual(face.calls[1]["project"] as String,"scratch");
    face.received(200,{"title"=>"Quick chat","ticket"=>"check","text"=>"No project\nDefault model\nq"});
    face.onUpdate(bitmap.getDc());
    face.select();
    Test.assertEqual(face.calls.size(),2);
    face.move(1);
    face.select();
    Test.assertEqual(face.calls[2]["op"] as String,"send");
    face.received(200,{"title"=>"Started","text"=>"Quick chat","delivered"=>true,
        "opened"=>{"id"=>"chat-1","project"=>"scratch"}});
    face.onUpdate(bitmap.getDc());
    face.select();
    Test.assertEqual(face.calls[3]["op"] as String,"history");
    Test.assertEqual(face.calls[3]["id"] as String,"chat-1");
    face.onHide();
    face = new LocalFace();
    face.onShow();
    face.received(200,board);
    face.tap(208,332);
    face.tap(208,300);
    face.tap(208,300);
    Test.assertEqual(face.calls[1]["id"] as String,"chat-1");
    face.onHide();
    Toybox.Application.Storage.deleteValue("lastChat");
    board.remove("chatProject");
    face = new LocalFace();
    face.onShow();
    face.received(200,board);
    face.tap(208,332);
    face.tap(208,300);
    face.onUpdate(bitmap.getDc());
    face.select();
    Test.assertEqual(face.calls[1]["op"] as String,"board");
    face.onHide();
    return true;
}

(:test)
function readerWidth(logger as Test.Logger) as Boolean {
    var bitmap = testSurface();
    var dc = new Canvas(bitmap.getDc(),screenBounds());
    var font = watchFont(31);
    var text = "Tests passed.\nOne question remains.\nMerge after checking?\nvery_long_name_without_spaces_0123456789";
    var lines = wrapAt(dc,text,font,316);
    Test.assertEqual(lines[0],"Tests passed.");
    var compact = "";
    for (var i=0; i<lines.size(); i++) {
        Test.assert(dc.getTextWidthInPixels(lines[i],font)<=316);
        compact += lines[i];
    }
    Test.assert(compact.find("very_long_name_without_spaces_0123456789")!=null);
    var height = dc.getFontHeight(font);
    var rows = readerRows(height);
    Test.assert(rows>1 && rows<=6 && height*(rows-1)<=185);
    return true;
}

(:test)
function pairingFormat(logger as Test.Logger) as Boolean {
    var c = new Connection("watch");
    var token = ":0123456789abcdef0123456789abcdef";
    Test.assert(!c.parse("ski:mac.tailnet"+token));
    Test.assert(!c.parse("watch:mac.tailnet/path"+token));
    Test.assert(!c.parse("watch:mac.tailnet.evil"+token));
    Test.assert(!c.parse("watch:mac@tailnet"+token));
    Test.assert(!c.parse("watch:mac.tailnet:short"));
    Test.assert(c.parse("watch:my-mac.tail123"+token));
    Test.assertEqual(c.endpoint,"https://my-mac.tail123.ts.net:8443/watch");
    return true;
}

(:test)
function waitingPreview(logger as Test.Logger) as Boolean {
    var face = new LocalFace();
    face.onShow();
    var t = {"id"=>"a","state"=>"waiting","project"=>"alpha","name"=>"Example"};
    face.received(200, {"projects"=>["alpha"],"draft"=>"","items"=>[t],"total"=>1,"running"=>0,"waiting"=>1});
    face.select();
    Test.assertEqual(face.calls[1]["op"] as String,"history");
    face.received(200,{"detail"=>t,"messages"=>[{"role"=>"assistant","text"=>"I need input."}],
        "link"=>"","draft"=>"","writable"=>false});
    var bitmap = testSurface();
    face.onUpdate(bitmap.getDc());
    face.select();
    face.select();
    face.onUpdate(bitmap.getDc());
    face.select();
    Test.assertEqual(face.calls.size(),2);
    face.onHide();
    return true;
}
