import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;

// All drawing and hit testing use the same 416-unit square. Keep the device's
// native text renderer and measure its glyphs back in those units.
class Viewport {
    public var side as Number;
    public var left as Number;
    public var top as Number;

    function initialize(width as Number, height as Number) {
        side = width < height ? width : height;
        left = (width-side)/2;
        top = (height-side)/2;
    }

    function px(n as Number) as Number { return (n*side+208)/416; }
    function units(n as Number) as Number { return (n*416+side-1)/side; }
    function contains(x as Number, y as Number) as Boolean {
        return x>=left && x<left+side && y>=top && y<top+side;
    }
    function localX(x as Number) as Number { return ((x-left)*416+side/2)/side; }
    function localY(y as Number) as Number { return ((y-top)*416+side/2)/side; }
}

function screenBounds() as Viewport {
    var s = System.getDeviceSettings();
    return new Viewport(s.screenWidth,s.screenHeight);
}

class Canvas {
    private var _dc as Dc;
    private var _v as Viewport;

    function initialize(dc as Dc, v as Viewport) {
        _dc = dc;
        _v = v;
        if (dc has :setAntiAlias) { dc.setAntiAlias(true); }
    }

    function setColor(fg as Number, bg as Number) as Void { _dc.setColor(fg,bg); }
    function setPenWidth(width as Number) as Void {
        var w = _v.px(width);
        _dc.setPenWidth(w>0 ? w : 1);
    }
    function getTextWidthInPixels(str as String, font as FontType) as Number {
        return _v.units(_dc.getTextWidthInPixels(str,font));
    }
    function getFontHeight(font as FontType) as Number {
        return _v.units(_dc.getFontHeight(font));
    }
    function drawText(x as Number, y as Number, font as FontType, str as String, flags as Number) as Void {
        _dc.drawText(_v.left+_v.px(x),_v.top+_v.px(y),font,str,flags);
    }
    function fillCircle(x as Number, y as Number, radius as Number) as Void {
        _dc.fillCircle(_v.left+_v.px(x),_v.top+_v.px(y),_v.px(radius));
    }
    function fillRectangle(x as Number, y as Number, width as Number, height as Number) as Void {
        _dc.fillRectangle(_v.left+_v.px(x),_v.top+_v.px(y),_v.px(width),_v.px(height));
    }
    function fillRoundedRectangle(x as Number, y as Number, width as Number, height as Number, radius as Number) as Void {
        _dc.fillRoundedRectangle(_v.left+_v.px(x),_v.top+_v.px(y),_v.px(width),_v.px(height),_v.px(radius));
    }
    function drawLine(x as Number, y as Number, x2 as Number, y2 as Number) as Void {
        _dc.drawLine(_v.left+_v.px(x),_v.top+_v.px(y),_v.left+_v.px(x2),_v.top+_v.px(y2));
    }
    function fillPolygon(points as Array<[Numeric,Numeric]>) as Void {
        for (var i=0; i<points.size(); ++i) {
            var p=points[i];
            p[0]=_v.left+_v.px(p[0].toNumber());
            p[1]=_v.top+_v.px(p[1].toNumber());
        }
        _dc.fillPolygon(points);
    }
}
