import Toybox.Lang;

module BookooScale {

    //! A radio the test drives by hand, through the client's on... callbacks.
    (:test)
    class FakeTransport extends ScaleTransport {
        var openOk as Boolean = true;
        var scanOk as Boolean = true;
        var connectOk as Boolean = true;
        var subscribeError as ScaleError = ERROR_NONE;
        var writeOk as Boolean = true;
        var written as Array<ByteArray> = [] as Array<ByteArray>;
        var closeCount as Number = 0;

        function initialize() {
            ScaleTransport.initialize();
        }

        function open() as Boolean {
            return openOk;
        }

        function startScan() as Boolean {
            return scanOk;
        }

        function connect() as Boolean {
            return connectOk;
        }

        function subscribe() as ScaleError {
            return subscribeError;
        }

        function write(bytes as ByteArray) as Boolean {
            if (writeOk) {
                written.add(bytes);
            }
            return writeOk;
        }

        function close() as Void {
            closeCount++;
        }
    }

    (:test)
    class RecordingListener extends ScaleListener {
        var states as Array<ScaleState> = [] as Array<ScaleState>;
        var lastError as ScaleError = ERROR_NONE;
        var lastReading as WeightReading?;
        var results as Array<CommandResult> = [] as Array<CommandResult>;

        function initialize() {
            ScaleListener.initialize();
        }

        function onStateChanged(state as ScaleState, error as ScaleError) as Void {
            states.add(state);
            lastError = error;
        }

        function onWeight(reading as WeightReading) as Void {
            lastReading = reading;
        }

        function onCommandResult(command as ScaleCommand, result as CommandResult) as Void {
            results.add(result);
        }
    }

    //! Helpers live in a class because a free (:test) function is run as a test.
    (:test)
    class TestSupport {
        static function connect(client as ScaleClient) as Void {
            client.connect();
            client.onOpened(true);
            client.onScaleFound();
            client.onLinkChanged(true);
            client.onSubscribed(true);
        }

        //! 123.45 g, +2.00 g/s, 1 ms, 85 %, 10 min: the web app's Jest example.
        static function samplePacket() as ByteArray {
            return seal([0x03, 0x0B, 0, 0, 1, 0, 0, 0x00, 0x30, 0x39, 0, 0x00, 0xC8, 85, 0, 10, 2, 1, 0, 0]b);
        }

        //! Set the checksum byte.
        static function seal(bytes as ByteArray) as ByteArray {
            bytes[PACKET_LENGTH - 1] = xorOf(bytes, PACKET_LENGTH - 1);
            return bytes;
        }
    }
}
