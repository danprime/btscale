# Garmin watch support

Reads a BOOKOO Mini Scale directly from a Garmin watch, without a phone or the web app.

- `bookoo-scale/`: **BookooScale**, a Monkey Barrel (Connect IQ library).
- `brew-scale-demo/`: a small watch app that uses it.

Targets the Fenix 6 family (Connect IQ API 3.1 or later).

**Status:** works on a Fenix 6 Pro with a real BOOKOO Mini Scale: connecting, weight, tare, start, stop, reset, bean
weight and ratio. It also builds for the other Fenix 6 models, which haven't been tried.

## Build and test

Needs the [Connect IQ SDK](https://developer.garmin.com/connect-iq/sdk/) with the Fenix 6 device
files, Java, and a developer key. The Monkey C extension for VS Code can make the key. Keep it outside
this repo. With the SDK's `bin` folder on the path, from this folder in PowerShell:

```powershell
# Unit tests, in the simulator
connectiq
barreltest -o bin/tests.prg -f bookoo-scale/monkey.jungle -d fenix6pro -y $env:CIQ_KEY
monkeydo bin/tests.prg fenix6pro /t

# Demo with a pretend scale (the simulator has no Bluetooth radio)
monkeyc -o bin/mock.prg -f brew-scale-demo/mock.jungle -d fenix6pro -y $env:CIQ_KEY
monkeydo bin/mock.prg fenix6pro

# Demo for the watch: copy the .prg to GARMIN/APPS on the watch over USB
monkeyc -o bin/BrewScale.prg -f brew-scale-demo/monkey.jungle -d fenix6pro -y $env:CIQ_KEY
```

Use your own model's id: `fenix6`, `fenix6pro`, `fenix6s`, `fenix6spro` or `fenix6xpro`.
The simulator can use real Bluetooth only through a Nordic nRF52 board.

Demo buttons: START connects, then starts and stops the timer. UP tares. Holding UP saves the
current weight as the bean weight, and the screen then shows the live ratio (tare before pouring). DOWN resets the timer,
which the scale needs after a stop before it will start again. BACK exits.

## Using the barrel

In your app's `manifest.xml`, add the `BluetoothLowEnergy` permission and
`<iq:depends name="BookooScale" version="0.1.0"/>`. In `monkey.jungle`, set
`base.barrelPath` to this barrel's `monkey.jungle`.

```
class MyListener extends BookooScale.ScaleListener {
    function initialize() { BookooScale.ScaleListener.initialize(); }

    function onWeight(reading as BookooScale.WeightReading) as Void {
        System.println(reading.grams);
    }
}

var listener = new MyListener();                              // keep a reference
var scale = new BookooScale.ScaleClient(listener, null);
scale.connect();
scale.tare();        // also startTimer(), stopTimer(), resetTimer()
scale.disconnect();  // from your app's onStop()
```

- `onStateChanged(state, error)` reports progress and why a connection ended.
- A command returns `RESULT_PENDING` when it was sent, and `onCommandResult` follows once. Any other
  result is final and nothing was sent.
- One command at a time. Without an answer in 5 seconds the result is `RESULT_TIMED_OUT` and the
  client reconnects, because Bluetooth allows no new request until the last is answered.
- When the link drops the client waits 30 seconds for the scale to return, then goes idle.
- The client holds the listener weakly. Create one client per app: Garmin allows one BLE delegate.
- Works in watch apps, widgets and data fields. Garmin gives watch faces no Bluetooth access.

## Protocol notes

Packets are described in [bookoo_protocols.md](../bookoo_protocols.md). This is BOOKOO's own protocol, not the
standard Weight Service (`0x181D`), so weight is always in grams.

The BOOKOO Ultra uses the same IDs and packets according to
[BOOKOO's notes](https://github.com/BooKooCode/OpenSource), but hasn't been tried. Start, stop and reset only work in the
scale's timing mode (or the Ultra's ratio mode), and reset only when the timer is stopped.

Where this differs from the web app, or the notes are unclear:

- **Command check bytes.** These are calculated, as BOOKOO's current notes say. The older table in
  `bookoo_protocols.md`, which the web app follows, has different values for start, stop and reset.
  The Mini Scale accepts both.
- **Negative weight.** The protocol doesn't give the sign byte's values. The web app treats 1 as negative;
  this also accepts an ASCII `-` (0x2D).
- **Confirmed writes.** Commands are first sent asking for confirmation. If the scale refuses, they are
  sent without.
