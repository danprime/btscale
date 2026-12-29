# Garmin watch support

Reads a BOOKOO Mini Scale directly from a Garmin watch, without a phone or the web app.

- `bookoo-scale/`: **BookooScale**, a Monkey Barrel (Connect IQ library).
- `brew-scale-demo/`: a small watch app that uses it.

Targets the Fenix 6 family and the Forerunner 955 (Connect IQ API 3.1 or later).

## Where things stand (2026-12-29)

- **Works on real hardware:** Fenix 6 Pro with a BOOKOO Mini Scale: connecting, weight, tare, start, stop, reset, bean
  weight and ratio.
- **Only tried in the simulator:** the "Prev" line, the buttons-only input, and everything on the Forerunner 955.
- **Only built:** the other Fenix 6 models.

Next steps:

1. Try the current build on the owner's Fenix 6 Pro and a friend's Forerunner 955 (they install it from a Mac). On the
   955, check that it connects, that holding UP saves the beans without taring, and that one press of BACK leaves.
2. Garmin Venu: put off by the owner. It has no UP or DOWN button, so tare, reset and saving the beans would need
   on-screen buttons, and the exact Venu model has to be known first.

The Forerunner 935 can't run it: Garmin gives apps no Bluetooth access on that watch.

## Set up a computer

Run this first. It finds everything by itself and says what is missing (`python` instead of `python3` on Windows):

```bash
python3 garmin/ciq.py check
```

1. **Java:** a JDK. 21 is known to work.
2. **Connect IQ SDK:** install Garmin's [SDK Manager](https://developer.garmin.com/connect-iq/sdk/), sign in with a
   Garmin account, and download the newest SDK (9.3.1 is known to work).
3. **Device files:** in the SDK Manager's Devices tab, download each watch you build for. They are grouped by API level:
   Fenix 6 under 3.4, Forerunner 955 under 5.2.
4. **Signing key:** see below.

Installing these is the owner's call: an agent should ask first. The SDK Manager has no command line, so someone has to
click through it.

### The signing key

Every build is signed with one private key, `developer_key.der`. It is not in this repo and must never be. The owner keeps
it in their secrets manager.

- **Restore it** to `.garmin/developer_key.der` in your user folder, or put it anywhere and set `CIQ_KEY` to its path.
- **It is a binary file.** Store it as a file attachment. If the secrets manager only takes text, store it as base64:

  ```powershell
  # Copy the key to the clipboard as text, to paste into the secrets manager
  [Convert]::ToBase64String([IO.File]::ReadAllBytes("$HOME\.garmin\developer_key.der")) | Set-Clipboard
  # Restore it, after copying the text from the secrets manager
  New-Item -ItemType Directory -Force "$HOME\.garmin" | Out-Null
  [IO.File]::WriteAllBytes("$HOME\.garmin\developer_key.der", [Convert]::FromBase64String((Get-Clipboard -Raw)))
  ```

- **Agents:** never print, copy, upload or commit the key, and never ask for it in chat. If it is missing, ask the owner to
  restore it.
- **Don't replace it with a new one** for a real watch. Garmin identifies the developer by this key, so an update signed
  with another key may be refused until the old app is removed.
- **Tests and the preview work with any key.** Without the owner's, make a throwaway one outside the repo and point
  `CIQ_KEY` at it: `openssl genrsa 4096 | openssl pkcs8 -topk8 -nocrypt -outform DER -out throwaway.der`

## Build, test and install

```bash
python3 garmin/ciq.py test            # unit tests, in the simulator (it opens by itself)
python3 garmin/ciq.py preview fr955   # the app with a pretend scale, in the simulator
python3 garmin/ciq.py build           # signed apps for the Fenix 6 Pro and Forerunner 955
```

Name a device to pick another: `fenix6`, `fenix6pro`, `fenix6s`, `fenix6spro`, `fenix6xpro` or `fr955`. One build only
works on one model. CI doesn't build or test any of this, so run all three before committing changes here.
The compiler warns that `_handler` is not used. That is expected: it keeps the Bluetooth delegate alive.

**Install:** plug in the watch and copy the `.prg` from `garmin/bin/` into `GARMIN/Apps`. Windows shows the watch in File
Explorer. A Mac needs [OpenMTP](https://openmtp.ganeshrvel.com), with Garmin Express closed. The file may vanish from the
folder, which is normal. The app is in the START list with the activities, not with the widgets.

## How the app behaves

The demo ignores the touchscreen, so a wet finger can't tare or stop the timer. Swiping right twice quickly still leaves.

Demo buttons: START connects, then starts and stops the timer. UP tares. Holding UP saves the
current weight as the bean weight, and the screen then shows the live ratio (tare before pouring). DOWN resets the timer,
which the scale needs after a stop before it will start again. BACK exits.

When the timer stops, the time and weight are saved. They show as "Prev: 3:05 286g" until the next brew starts, also
after reopening the app. Runs under 10 seconds aren't saved.

## Learned the hard way

- The scale ignores start after a stop until its timer is reset. The pretend scale does the same.
- A stop is noticed from the scale's own clock, so a stop made on the scale counts too.
- On the first try, the watch never answered the Bluetooth profile registration. The client now waits 3 seconds and
  scans anyway.
- A touchscreen reports taps and swipes as button behaviors. The app listens for real keys instead. A swipe right still
  arrives as the BACK key, but without `onKeyPressed` first.
- The simulator has no Bluetooth (without a Nordic nRF52 board), so the real build only ever shows "Searching" there.
- An app can have three timers at once. The client and the clock on screen use one each, and the pretend scale the third.
- Every free function marked `(:test)` runs as a test, so test helpers live in a class.
- Apps can't use the LIGHT button.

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
