import Toybox.Lang;
import Toybox.Application.Properties;
import Toybox.Application.Storage;
import Toybox.Communications;

class Connection {
    public var endpoint as String = ENDPOINT;
    public var auth as String = AUTH;
    public var problem as String = "";
    private var _code as String = "";
    private var _role as String;
    private var _claim as String = "";

    function initialize(role as String) {
        _role = role;
        if (AUTH.length() > 0) { return; }
        var code = Properties.getValue("pairCode");
        if (!(code instanceof String) || code.length() == 0) { return; }
        if (!parse(code)) { problem = "Check app code"; return; }
        var device = Storage.getValue("device");
        if (device instanceof Array && device.size()==3 && _code.equals(device[0] as String)) {
            auth = "Bearer " + (device[1] as String);
        }
    }

    function parse(code as String) as Boolean {
        var prefix = _role + ":";
        var end = code.length()-33;
        if (code.find(prefix)!=0 || end <= prefix.length() || end>156 ||
            !":".equals(code.substring(end,end+1))) { return false; }
        var host = code.substring(prefix.length(),end) as String;
        var token = code.substring(end+1,code.length()) as String;
        var dot = host.find(".");
        if (dot == null || dot == 0 || dot == host.length()-1 ||
                (host.substring(dot+1,host.length()) as String).find(".")!=null) { return false; }
        if (!valid(host,"abcdefghijklmnopqrstuvwxyz0123456789-.") || !valid(token,"0123456789abcdef")) { return false; }
        _code = code;
        _claim = token;
        endpoint = "https://" + host + ".ts.net:8443/" + _role;
        return true;
    }

    private function valid(text as String, allowed as String) as Boolean {
        var chars = text.toCharArray();
        for (var i=0; i<chars.size(); ++i) {
            if (allowed.find(chars[i].toString())==null) { return false; }
        }
        return true;
    }

    function retry() as Boolean { return problem.equals("Check connection"); }

    function ready() as Boolean { return auth.length()>0; }
    function pending() as Boolean { return _claim.length()>0 && !ready() && problem.length()==0; }

    function claim(callback as Method(code as Number, data as Communications.ContentType or Null) as Void) as Void {
        problem = "";
        var base = endpoint.substring(0,endpoint.length()-_role.length()) as String;
        Communications.makeWebRequest(base+"pair/"+_role, {}, {
            :method=>Communications.HTTP_REQUEST_METHOD_POST,
            :headers=>{"Authorization"=>"Pair "+_claim, "Content-Type"=>Communications.REQUEST_CONTENT_TYPE_JSON},
            :responseType=>Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
        }, callback);
    }

    function complete(status as Number, data as Communications.ContentType or Null) as Void {
        if (status==200 && data instanceof Dictionary && data["key"] instanceof String &&
            (data["key"] as String).length()==64 && _code.equals(Properties.getValue("pairCode") as String?)) {
            var key = data["key"] as String;
            Storage.setValue("device", [_code,key,endpoint]);
            auth = "Bearer " + key;
            return;
        }
        problem = status==401 ? "Get a new code" : (status==403 ? "Phone blocked" : "Check connection");
    }
}
