import Toybox.Lang;

//! The BOOKOO Mini Scale's packets. See bookoo_protocols.md in the btscale repo.
module BookooScale {

    const SERVICE_UUID = "00000FFE-0000-1000-8000-00805F9B34FB";
    const WEIGHT_UUID = "0000FF11-0000-1000-8000-00805F9B34FB";
    const COMMAND_UUID = "0000FF12-0000-1000-8000-00805F9B34FB";

    const PACKET_LENGTH = 20;

    //! One weight packet, decoded.
    class WeightReading {
        var centigrams as Number;      // signed, exact: 1850 is 18.50 g
        var grams as Float;
        var flowRate as Float;         // grams per second, signed
        var milliseconds as Number;    // the scale's own timer
        var batteryPercent as Number;
        var standbyMinutes as Number;
        var beepLevel as Number;
        var flowSmoothing as Boolean;

        function initialize(bytes as ByteArray) {
            centigrams = applySign(bytes[6], (bytes[7] << 16) | (bytes[8] << 8) | bytes[9]);
            grams = centigrams / 100.0f;
            flowRate = applySign(bytes[10], (bytes[11] << 8) | bytes[12]) / 100.0f;
            milliseconds = (bytes[2] << 16) | (bytes[3] << 8) | bytes[4];
            batteryPercent = bytes[13];
            standbyMinutes = (bytes[14] << 8) | bytes[15];
            beepLevel = bytes[16];
            flowSmoothing = bytes[17] != 0;
        }
    }

    //! Decode a notification. Returns null for anything that is not a whole,
    //! undamaged weight packet.
    function parseWeight(bytes as ByteArray) as WeightReading? {
        if (bytes.size() != PACKET_LENGTH || bytes[0] != 0x03 || bytes[1] != 0x0B) {
            return null;
        }
        if (xorOf(bytes, PACKET_LENGTH - 1) != bytes[PACKET_LENGTH - 1]) {
            return null;
        }
        return new WeightReading(bytes);
    }

    //! XOR of the first count bytes.
    function xorOf(bytes as ByteArray, count as Number) as Number {
        var sum = 0;
        for (var i = 0; i < count; i++) {
            sum ^= bytes[i];
        }
        return sum & 0xFF;
    }

    //! The protocol only says the sign byte is "+/-". The web app reads 1 as
    //! negative; an ASCII '-' is accepted too.
    function applySign(signByte as Number, value as Number) as Number {
        return (signByte == 1 || signByte == 0x2D) ? -value : value;
    }

    //! BOOKOO's current protocol notes say the last byte is the XOR of the others.
    //! Their older table, which the web app follows, lists different last bytes
    //! for start, stop and reset.
    function commandBytes(command as ScaleCommand) as ByteArray {
        var code = 0x01; // tare
        if (command == COMMAND_START) {
            code = 0x04;
        } else if (command == COMMAND_STOP) {
            code = 0x05;
        } else if (command == COMMAND_RESET) {
            code = 0x06;
        }
        var bytes = [0x03, 0x0A, code, 0x00, 0x00, 0x00]b;
        bytes[5] = xorOf(bytes, 5);
        return bytes;
    }
}
