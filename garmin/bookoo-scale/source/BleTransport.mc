import Toybox.Lang;
import Toybox.BluetoothLowEnergy;

module BookooScale {

    enum ProfileState {
        PROFILE_UNREGISTERED,
        PROFILE_REGISTERING,
        PROFILE_REGISTERED
    }

    //! The real radio. An app can have only one BLE delegate, so create one
    //! ScaleClient per app and reuse it.
    class BleTransport extends ScaleTransport {
        private var _registration as ProfileState = PROFILE_UNREGISTERED;
        // Never read: it keeps the delegate alive, whatever the system does.
        private var _handler as BleHandler?;
        private var _scanning as Boolean = false;
        private var _found as BluetoothLowEnergy.ScanResult?;
        private var _device as BluetoothLowEnergy.Device?;
        private var _commandChar as BluetoothLowEnergy.Characteristic?;
        private var _confirmWrites as Boolean = true;
        private var _lastWrite as ByteArray?;

        function initialize() {
            ScaleTransport.initialize();
        }

        function open() as Boolean {
            setFailureDetail(null);
            if (!(Toybox has :BluetoothLowEnergy)) {
                setFailureDetail("not supported");
                return false;
            }
            if (_registration == PROFILE_REGISTERED) {
                notifyOpened(true);
                return true;
            }
            if (_registration == PROFILE_REGISTERING) {
                return true;
            }
            try {
                var handler = new BleHandler(self);
                _handler = handler;
                BluetoothLowEnergy.setDelegate(handler);
                _registration = PROFILE_REGISTERING;
                BluetoothLowEnergy.registerProfile({
                    :uuid => BluetoothLowEnergy.stringToUuid(SERVICE_UUID),
                    :characteristics => [
                        {
                            :uuid => BluetoothLowEnergy.stringToUuid(WEIGHT_UUID),
                            :descriptors => [BluetoothLowEnergy.cccdUuid()]
                        },
                        {
                            :uuid => BluetoothLowEnergy.stringToUuid(COMMAND_UUID)
                        }
                    ]
                });
                return true;
            } catch (ex) {
                _registration = PROFILE_UNREGISTERED;
                setFailureDetail("register: " + ex.getErrorMessage());
                return false;
            }
        }

        function startScan() as Boolean {
            _found = null;
            try {
                BluetoothLowEnergy.setScanState(BluetoothLowEnergy.SCAN_STATE_SCANNING);
                _scanning = true;
                return true;
            } catch (ex) {
                setFailureDetail("scan: " + ex.getErrorMessage());
                return false;
            }
        }

        function connect() as Boolean {
            var found = _found;
            if (found == null) {
                return false;
            }
            try {
                _device = BluetoothLowEnergy.pairDevice(found);
            } catch (ex) {
                _device = null;
            }
            _found = null;
            return _device != null;
        }

        function subscribe() as ScaleError {
            var device = _device;
            if (device == null) {
                return ERROR_CONNECT_FAILED;
            }
            var service = device.getService(BluetoothLowEnergy.stringToUuid(SERVICE_UUID));
            if (service == null) {
                return ERROR_SERVICE_MISSING;
            }
            var weightChar = service.getCharacteristic(BluetoothLowEnergy.stringToUuid(WEIGHT_UUID));
            _commandChar = service.getCharacteristic(BluetoothLowEnergy.stringToUuid(COMMAND_UUID));
            if (weightChar == null || _commandChar == null) {
                return ERROR_SERVICE_MISSING;
            }
            var cccd = weightChar.getDescriptor(BluetoothLowEnergy.cccdUuid());
            if (cccd == null) {
                return ERROR_SERVICE_MISSING;
            }
            try {
                cccd.requestWrite([0x01, 0x00]b);
                return ERROR_NONE;
            } catch (ex) {
                return ERROR_SUBSCRIBE_FAILED;
            }
        }

        function write(bytes as ByteArray) as Boolean {
            var commandChar = _commandChar;
            if (commandChar == null) {
                return false;
            }
            try {
                _lastWrite = bytes;
                commandChar.requestWrite(bytes, {
                    :writeType => _confirmWrites
                        ? BluetoothLowEnergy.WRITE_TYPE_WITH_RESPONSE
                        : BluetoothLowEnergy.WRITE_TYPE_DEFAULT
                });
                return true;
            } catch (ex) {
                _lastWrite = null;
                return false;
            }
        }

        function close() as Void {
            stopScan();
            var device = _device;
            _found = null;
            _device = null;
            _commandChar = null;
            _lastWrite = null;
            if (device != null) {
                try {
                    BluetoothLowEnergy.unpairDevice(device);
                } catch (ex) {
                    // Already gone, which is what we wanted.
                }
            }
        }

        private function stopScan() as Void {
            if (!_scanning) {
                return;
            }
            _scanning = false;
            try {
                BluetoothLowEnergy.setScanState(BluetoothLowEnergy.SCAN_STATE_OFF);
            } catch (ex) {
                // Bluetooth was switched off, so nothing is scanning.
            }
        }

        private function notifyOpened(ok as Boolean) as Void {
            var c = client();
            if (c != null) {
                c.onOpened(ok);
            }
        }

        // Called by BleHandler.

        function handleRegistered(status as Number) as Void {
            var ok = status == BluetoothLowEnergy.STATUS_SUCCESS;
            if (!ok) {
                setFailureDetail("register status " + status);
            }
            _registration = ok ? PROFILE_REGISTERED : PROFILE_UNREGISTERED;
            notifyOpened(ok);
        }

        //! A bad status only matters if the scan is really off.
        function handleScanState(state as Number, status as Number) as Void {
            if (!_scanning || status == BluetoothLowEnergy.STATUS_SUCCESS) {
                return;
            }
            setFailureDetail("scan status " + status + "/" + state);
            if (state == BluetoothLowEnergy.SCAN_STATE_SCANNING) {
                return;
            }
            _scanning = false;
            var c = client();
            if (c != null) {
                c.onScanFailed();
            }
        }

        function handleScanResult(result as BluetoothLowEnergy.ScanResult) as Void {
            if (!_scanning || !advertisesScale(result)) {
                return;
            }
            stopScan();
            _found = result;
            var c = client();
            if (c != null) {
                c.onScaleFound();
            }
        }

        private function advertisesScale(result as BluetoothLowEnergy.ScanResult) as Boolean {
            var wanted = BluetoothLowEnergy.stringToUuid(SERVICE_UUID);
            var uuids = result.getServiceUuids();
            for (var uuid = uuids.next(); uuid != null; uuid = uuids.next()) {
                if (uuid.equals(wanted)) {
                    return true;
                }
            }
            return false;
        }

        function handleLink(connected as Boolean) as Void {
            if (_device == null) {
                return; // late news about a link we already closed
            }
            if (!connected) {
                _commandChar = null;
                _lastWrite = null;
            }
            var c = client();
            if (c != null) {
                c.onLinkChanged(connected);
            }
        }

        function handleSubscribed(ok as Boolean) as Void {
            var c = client();
            if (c != null) {
                c.onSubscribed(ok);
            }
        }

        function handleWritten(ok as Boolean) as Void {
            var bytes = _lastWrite;
            if (bytes == null) {
                return;
            }
            if (!ok && _confirmWrites) {
                // The scale may only take unconfirmed writes. Repeating any of
                // our commands is harmless, so try once more that way.
                _confirmWrites = false;
                if (write(bytes)) {
                    return;
                }
            }
            _lastWrite = null;
            var c = client();
            if (c != null) {
                c.onWritten(ok);
            }
        }

        function handlePacket(bytes as ByteArray) as Void {
            var c = client();
            if (c != null) {
                c.onPacket(bytes);
            }
        }
    }

    //! Garmin's delegate. Weak, because the transport already holds this object.
    class BleHandler extends BluetoothLowEnergy.BleDelegate {
        private var _transport as WeakReference;

        function initialize(transport as BleTransport) {
            BleDelegate.initialize();
            _transport = transport.weak();
        }

        private function transport() as BleTransport? {
            return _transport.stillAlive() ? _transport.get() as BleTransport? : null;
        }

        function onProfileRegister(uuid as BluetoothLowEnergy.Uuid, status as BluetoothLowEnergy.Status) as Void {
            var t = transport();
            if (t != null && uuid.equals(BluetoothLowEnergy.stringToUuid(SERVICE_UUID))) {
                t.handleRegistered(status as Number);
            }
        }

        function onScanStateChange(scanState as BluetoothLowEnergy.ScanState, status as BluetoothLowEnergy.Status) as Void {
            var t = transport();
            if (t != null) {
                t.handleScanState(scanState as Number, status as Number);
            }
        }

        function onScanResults(scanResults as BluetoothLowEnergy.Iterator) as Void {
            var t = transport();
            if (t == null) {
                return;
            }
            for (var result = scanResults.next(); result != null; result = scanResults.next()) {
                t.handleScanResult(result as BluetoothLowEnergy.ScanResult);
            }
        }

        function onConnectedStateChanged(device as BluetoothLowEnergy.Device, state as BluetoothLowEnergy.ConnectionState) as Void {
            var t = transport();
            if (t != null) {
                t.handleLink(state == BluetoothLowEnergy.CONNECTION_STATE_CONNECTED);
            }
        }

        function onDescriptorWrite(descriptor as BluetoothLowEnergy.Descriptor, status as BluetoothLowEnergy.Status) as Void {
            var t = transport();
            if (t != null) {
                t.handleSubscribed(status == BluetoothLowEnergy.STATUS_SUCCESS);
            }
        }

        function onCharacteristicWrite(characteristic as BluetoothLowEnergy.Characteristic, status as BluetoothLowEnergy.Status) as Void {
            var t = transport();
            if (t != null) {
                t.handleWritten(status == BluetoothLowEnergy.STATUS_SUCCESS);
            }
        }

        function onCharacteristicChanged(characteristic as BluetoothLowEnergy.Characteristic, value as ByteArray) as Void {
            var t = transport();
            if (t != null) {
                t.handlePacket(value);
            }
        }
    }
}
