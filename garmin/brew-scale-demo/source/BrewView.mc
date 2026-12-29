import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Timer;
import Toybox.WatchUi;

// From the watch's 64 colours.
const COLOR_MAIN = 0xFFFFFF;
const COLOR_QUIET = 0xAAAAAA;
const COLOR_GO = 0x55FF55;
const COLOR_STOPPED = 0xFFAA00;

// Where the Fenix 6 buttons sit, in degrees anticlockwise from 3 o'clock.
const START_ANGLE = 31;
const UP_ANGLE = 180;
const DOWN_ANGLE = 208;

const LOW_BATTERY_PERCENT = 20;

class BrewView extends WatchUi.View {
    private const CLOCK_REFRESH_MS = 1000;
    private var _model as BrewModel;
    private var _clockTimer as Timer.Timer?;

    function initialize(model as BrewModel) {
        View.initialize();
        _model = model;
    }

    //! Weight readings redraw the screen, but without a scale nothing would, and
    //! the clock would freeze.
    function onShow() as Void {
        var timer = new Timer.Timer();
        timer.start(method(:onClockTick), CLOCK_REFRESH_MS, true);
        _clockTimer = timer;
    }

    function onHide() as Void {
        var timer = _clockTimer;
        _clockTimer = null;
        if (timer != null) {
            timer.stop();
        }
    }

    function onClockTick() as Void {
        WatchUi.requestUpdate();
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(COLOR_MAIN, Graphics.COLOR_BLACK);
        dc.clear();
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }

        drawText(dc, 0.5, 0.08, Graphics.FONT_XTINY, COLOR_QUIET, clockText());
        var reading = _model.reading;
        if (reading != null) {
            drawReading(dc, reading);
        } else {
            drawStatus(dc);
        }
    }

    private function drawReading(dc as Graphics.Dc, reading as BookooScale.WeightReading) as Void {
        var running = _model.timerRunning;
        var stopped = _model.needsReset();
        var timerColor = running ? COLOR_GO : (stopped ? COLOR_STOPPED : COLOR_MAIN);
        drawText(dc, 0.5, 0.24, Graphics.FONT_NUMBER_MILD, timerColor,
            formatTime(reading.milliseconds));

        drawWeight(dc, reading.grams.format("%.1f"));

        drawBrewLine(dc, reading);
        drawBattery(dc, reading.batteryPercent);

        drawButtonMark(dc, UP_ANGLE, COLOR_MAIN);
        drawHint(dc, 0.05, 0.5, Graphics.TEXT_JUSTIFY_LEFT, "TARE");
        if (stopped) {
            drawButtonMark(dc, DOWN_ANGLE, COLOR_STOPPED);
            drawHint(dc, 0.11, 0.73, Graphics.TEXT_JUSTIFY_LEFT, "RESET");
        } else {
            drawButtonMark(dc, START_ANGLE, running ? COLOR_STOPPED : COLOR_GO);
            drawStartIcon(dc, running);
        }
    }

    //! Under the weight: a message, else the previous brew until the timer
    //! starts, else the ratio and flow.
    private function drawBrewLine(dc as Graphics.Dc, reading as BookooScale.WeightReading) as Void {
        var y = 0.74;
        var flow = reading.flowRate.format("%.1f") + " g/s";
        var ratio = _model.ratio();
        if (_model.status.length() > 0) {
            drawText(dc, 0.57, y, Graphics.FONT_XTINY,
                _model.statusIsProblem ? COLOR_STOPPED : COLOR_MAIN, _model.status);
        } else if (_model.previousBrew != null && reading.milliseconds == 0) {
            drawPreviousBrew(dc, y);
        } else if (_model.beanGrams == null && reading.milliseconds == 0) {
            drawText(dc, 0.5, y, Graphics.FONT_XTINY, COLOR_QUIET, "Hold UP: save beans");
        } else if (ratio == null) {
            drawText(dc, 0.57, y, Graphics.FONT_TINY, COLOR_QUIET, flow);
        } else if (_model.needsReset()) {
            // RESET takes the left side, and nothing is flowing.
            drawText(dc, 0.57, y, Graphics.FONT_SMALL, COLOR_MAIN, "1:" + ratio.format("%.1f"));
        } else {
            drawText(dc, 0.35, y, Graphics.FONT_SMALL, COLOR_MAIN, "1:" + ratio.format("%.1f"));
            drawText(dc, 0.67, y, Graphics.FONT_TINY, COLOR_QUIET, flow);
        }
    }

    private function drawPreviousBrew(dc as Graphics.Dc, y as Float) as Void {
        var brew = _model.previousBrew;
        if (brew != null) {
            drawText(dc, 0.5, y, Graphics.FONT_XTINY, COLOR_QUIET, "Prev: " + brew);
        }
    }

    //! Not connected: say what is going on instead of showing empty numbers.
    private function drawStatus(dc as Graphics.Dc) as Void {
        drawText(dc, 0.5, 0.47, Graphics.FONT_MEDIUM, COLOR_MAIN, _model.status);
        var problem = _model.problemDetail();
        if (problem != null) {
            drawText(dc, 0.5, 0.62, Graphics.FONT_XTINY, COLOR_QUIET, problem);
        }
        drawPreviousBrew(dc, 0.76);
        drawButtonMark(dc, START_ANGLE, _model.isIdle() ? COLOR_GO : COLOR_STOPPED);
        drawHint(dc, 0.89, 0.25, Graphics.TEXT_JUSTIFY_RIGHT, _model.isIdle() ? "CONNECT" : "CANCEL");
    }

    //! As big as fits between the TARE hint and the right edge, with a small g.
    private function drawWeight(dc as Graphics.Dc, text as String) as Void {
        var left = dc.getWidth() * 0.21;
        var room = dc.getWidth() * 0.96 - left;
        var unit = " g";
        var unitWidth = dc.getTextWidthInPixels(unit, Graphics.FONT_TINY);
        var fonts = [Graphics.FONT_NUMBER_THAI_HOT, Graphics.FONT_NUMBER_HOT,
            Graphics.FONT_NUMBER_MEDIUM, Graphics.FONT_NUMBER_MILD];
        var font = fonts[0];
        var width = 0;
        for (var i = 0; i < fonts.size(); i++) {
            font = fonts[i];
            width = dc.getTextWidthInPixels(text, font);
            if (width + unitWidth <= room) {
                break;
            }
        }
        var x = left + (room - width - unitWidth) / 2;
        var y = dc.getHeight() * 0.5;
        dc.setColor(COLOR_MAIN, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, font, text, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.setColor(COLOR_QUIET, Graphics.COLOR_TRANSPARENT);
        // Level with the bottom of the digits.
        dc.drawText(x + width, y + dc.getFontHeight(font) * 0.2, Graphics.FONT_TINY, unit,
            Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    private function drawBattery(dc as Graphics.Dc, percent as Number) as Void {
        var width = 26;
        var height = 13;
        var x = dc.getWidth() / 2 - width / 2;
        var y = (dc.getHeight() * 0.88).toNumber() - height / 2;
        dc.setPenWidth(1);
        dc.setColor(COLOR_QUIET, Graphics.COLOR_TRANSPARENT);
        dc.drawRectangle(x, y, width, height);
        dc.fillRectangle(x + width, y + 4, 2, height - 8);
        if (percent <= LOW_BATTERY_PERCENT) {
            dc.setColor(Graphics.COLOR_RED, Graphics.COLOR_TRANSPARENT);
        }
        var level = percent > 100 ? 100 : percent;
        dc.fillRectangle(x + 2, y + 2, (width - 4) * level / 100, height - 4);
    }

    //! A short bar on the rim, beside the real button.
    private function drawButtonMark(dc as Graphics.Dc, angle as Number, color as Graphics.ColorType) as Void {
        dc.setPenWidth(6);
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.drawArc(dc.getWidth() / 2, dc.getHeight() / 2, dc.getWidth() / 2 - 3,
            Graphics.ARC_COUNTER_CLOCKWISE, angle - 8, angle + 8);
        dc.setPenWidth(1);
    }

    //! Play when START would start the timer, a square when it would stop it.
    private function drawStartIcon(dc as Graphics.Dc, running as Boolean) as Void {
        var x = (dc.getWidth() * 0.83).toNumber();
        var y = (dc.getHeight() * 0.25).toNumber();
        dc.setColor(running ? COLOR_STOPPED : COLOR_GO, Graphics.COLOR_TRANSPARENT);
        if (running) {
            dc.fillRectangle(x - 7, y - 7, 14, 14);
        } else {
            dc.fillPolygon([[x - 6, y - 8], [x - 6, y + 8], [x + 8, y]]);
        }
    }

    private function drawHint(dc as Graphics.Dc, x as Float, y as Float, justify as Number, text as String) as Void {
        dc.setColor(COLOR_QUIET, Graphics.COLOR_TRANSPARENT);
        dc.drawText(dc.getWidth() * x, dc.getHeight() * y, Graphics.FONT_XTINY, text,
            justify | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    private function drawText(dc as Graphics.Dc, x as Float, y as Float, font as Graphics.FontDefinition,
            color as Graphics.ColorType, text as String) as Void {
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.drawText(dc.getWidth() * x, dc.getHeight() * y, font, text,
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    //! The time of day, in the watch's own 12- or 24-hour style.
    private function clockText() as String {
        var now = System.getClockTime();
        var hour = now.hour;
        if (!System.getDeviceSettings().is24Hour) {
            hour = hour % 12 == 0 ? 12 : hour % 12;
        }
        return hour + ":" + now.min.format("%02d");
    }
}
