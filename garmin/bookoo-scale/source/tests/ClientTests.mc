import Toybox.Lang;
import Toybox.Test;

module BookooScale {

    (:test)
    function testConnectsAndDeliversWeight(logger as Test.Logger) as Boolean {
        var listener = new RecordingListener();
        var client = new ScaleClient(listener, new FakeTransport());
        TestSupport.connect(client);
        client.onPacket(TestSupport.samplePacket());
        var reading = listener.lastReading;
        var ok = client.getState() == STATE_READY
            && listener.states.size() == 5
            && reading != null && reading.centigrams == 12345;
        client.disconnect();
        return ok && client.getState() == STATE_IDLE;
    }

    (:test)
    function testEveryStepTimesOutToIdle(logger as Test.Logger) as Boolean {
        var expected = [ERROR_SCALE_NOT_FOUND, ERROR_CONNECT_TIMEOUT, ERROR_SUBSCRIBE_FAILED];
        for (var step = 0; step < expected.size(); step++) {
            var listener = new RecordingListener();
            var transport = new FakeTransport();
            var client = new ScaleClient(listener, transport);
            client.connect();
            client.onOpened(true);
            if (step > 0) { client.onScaleFound(); }
            if (step > 1) { client.onLinkChanged(true); }
            client.onDeadline();
            if (client.getState() != STATE_IDLE || listener.lastError != expected[step]
                    || transport.closeCount != 1) {
                logger.error("step " + step + " ended with error " + listener.lastError);
                return false;
            }
        }
        return true;
    }

    (:test)
    function testScansWhenRegistrationGetsNoAnswer(logger as Test.Logger) as Boolean {
        var listener = new RecordingListener();
        var client = new ScaleClient(listener, new FakeTransport());
        client.connect();
        client.onDeadline();
        var ok = client.getState() == STATE_SCANNING;
        client.onOpened(true);
        ok = ok && client.getState() == STATE_SCANNING;
        client.disconnect();
        return ok;
    }

    (:test)
    function testReportsScanFailure(logger as Test.Logger) as Boolean {
        var listener = new RecordingListener();
        var transport = new FakeTransport();
        var client = new ScaleClient(listener, transport);
        client.connect();
        client.onOpened(true);
        client.onScanFailed();
        Test.assertEqual(client.getState(), STATE_IDLE);
        Test.assertEqual(listener.lastError, ERROR_SCAN_FAILED);

        transport.scanOk = false;
        client.connect();
        client.onOpened(true);
        return client.getState() == STATE_IDLE && listener.lastError == ERROR_SCAN_FAILED;
    }

    (:test)
    function testReportsMissingBluetoothAndService(logger as Test.Logger) as Boolean {
        var listener = new RecordingListener();
        var transport = new FakeTransport();
        var client = new ScaleClient(listener, transport);
        transport.openOk = false;
        client.connect();
        Test.assertEqual(listener.lastError, ERROR_BLUETOOTH_UNAVAILABLE);

        transport.openOk = true;
        transport.subscribeError = ERROR_SERVICE_MISSING;
        client.connect();
        client.onOpened(true);
        client.onScaleFound();
        client.onLinkChanged(true);
        return client.getState() == STATE_IDLE && listener.lastError == ERROR_SERVICE_MISSING;
    }

    (:test)
    function testCommandLifecycle(logger as Test.Logger) as Boolean {
        var listener = new RecordingListener();
        var transport = new FakeTransport();
        var client = new ScaleClient(listener, transport);
        Test.assertEqual(client.tare(), RESULT_NOT_CONNECTED);
        TestSupport.connect(client);

        Test.assertEqual(client.tare(), RESULT_PENDING);
        Test.assertEqual(client.startTimer(), RESULT_BUSY);
        client.onWritten(true);
        Test.assertEqual(client.stopTimer(), RESULT_PENDING);
        client.onWritten(false);
        transport.writeOk = false;
        Test.assertEqual(client.tare(), RESULT_FAILED);
        client.disconnect();

        return transport.written.size() == 2
            && listener.results.size() == 2
            && listener.results[0] == RESULT_OK
            && listener.results[1] == RESULT_FAILED;
    }

    (:test)
    function testCommandTimeoutResetsLink(logger as Test.Logger) as Boolean {
        var listener = new RecordingListener();
        var transport = new FakeTransport();
        var client = new ScaleClient(listener, transport);
        TestSupport.connect(client);
        client.tare();
        client.onDeadline();
        var ok = listener.results.size() == 1
            && listener.results[0] == RESULT_TIMED_OUT
            && client.getState() == STATE_SCANNING
            && listener.lastError == ERROR_LINK_RESET
            && transport.closeCount == 1;
        client.disconnect();
        return ok;
    }

    (:test)
    function testLostLinkFailsCommandAndReconnects(logger as Test.Logger) as Boolean {
        var listener = new RecordingListener();
        var client = new ScaleClient(listener, new FakeTransport());
        TestSupport.connect(client);
        client.tare();
        client.onLinkChanged(false);
        Test.assertEqual(client.getState(), STATE_CONNECTING);
        Test.assertEqual(listener.lastError, ERROR_DISCONNECTED);
        Test.assertEqual(listener.results[0], RESULT_DISCONNECTED);

        client.onLinkChanged(true);
        client.onSubscribed(true);
        var ok = client.getState() == STATE_READY && client.tare() == RESULT_PENDING;
        client.disconnect();
        return ok;
    }

    (:test)
    function testIgnoresLateCallbacks(logger as Test.Logger) as Boolean {
        var listener = new RecordingListener();
        var client = new ScaleClient(listener, new FakeTransport());
        TestSupport.connect(client);
        client.disconnect();
        var count = listener.states.size();
        client.onOpened(true);
        client.onScaleFound();
        client.onLinkChanged(true);
        client.onSubscribed(true);
        client.onWritten(true);
        client.onPacket(TestSupport.samplePacket());
        return listener.states.size() == count && listener.lastReading == null
            && listener.results.size() == 0;
    }

    //! A reference cycle would keep the client alive, and leak it.
    (:test)
    function testClientIsReleased(logger as Test.Logger) as Boolean {
        var listener = new RecordingListener();
        var client = new ScaleClient(listener, new FakeTransport()) as ScaleClient?;
        var ref = (client as ScaleClient).weak();
        TestSupport.connect(client as ScaleClient);
        (client as ScaleClient).disconnect();
        client = null;
        return !ref.stillAlive();
    }
}
