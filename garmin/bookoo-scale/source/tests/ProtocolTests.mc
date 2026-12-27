import Toybox.Lang;
import Toybox.Test;

module BookooScale {

    (:test)
    function testParsesSamplePacket(logger as Test.Logger) as Boolean {
        var r = parseWeight(TestSupport.samplePacket());
        if (r == null) {
            return false;
        }
        Test.assertEqual(r.centigrams, 12345);
        Test.assert((r.grams - 123.45f).abs() < 0.001f);
        Test.assert((r.flowRate - 2.0f).abs() < 0.001f);
        Test.assertEqual(r.milliseconds, 1);
        Test.assertEqual(r.batteryPercent, 85);
        Test.assertEqual(r.standbyMinutes, 10);
        Test.assertEqual(r.beepLevel, 2);
        return r.flowSmoothing;
    }

    (:test)
    function testParsesNegativeWeight(logger as Test.Logger) as Boolean {
        var signs = [0x01, 0x2D];
        for (var i = 0; i < signs.size(); i++) {
            var bytes = TestSupport.samplePacket();
            bytes[6] = signs[i];
            bytes[10] = signs[i];
            var r = parseWeight(TestSupport.seal(bytes));
            if (r == null || r.centigrams != -12345 || r.flowRate >= 0) {
                return false;
            }
        }
        return true;
    }

    (:test)
    function testReadsHighBytesAsUnsigned(logger as Test.Logger) as Boolean {
        var bytes = TestSupport.samplePacket();
        bytes[2] = 0xFF;
        bytes[3] = 0xFE;
        bytes[4] = 0xFD;
        bytes[7] = 0x01;
        bytes[8] = 0xFF;
        bytes[9] = 0xFF;
        var r = parseWeight(TestSupport.seal(bytes));
        return r != null && r.milliseconds == 0xFFFEFD && r.centigrams == 0x01FFFF;
    }

    (:test)
    function testRejectsBadPackets(logger as Test.Logger) as Boolean {
        var badSum = TestSupport.samplePacket();
        badSum[9] = 0x38;
        var wrongType = TestSupport.samplePacket();
        wrongType[1] = 0x0C;
        return parseWeight([]b) == null
            && parseWeight([0x03, 0x0B, 0x00]b) == null
            && parseWeight(badSum) == null
            && parseWeight(TestSupport.seal(wrongType)) == null;
    }

    (:test)
    function testCommandBytes(logger as Test.Logger) as Boolean {
        return commandBytes(COMMAND_TARE).equals([0x03, 0x0A, 0x01, 0x00, 0x00, 0x08]b)
            && commandBytes(COMMAND_START).equals([0x03, 0x0A, 0x04, 0x00, 0x00, 0x0D]b)
            && commandBytes(COMMAND_STOP).equals([0x03, 0x0A, 0x05, 0x00, 0x00, 0x0C]b)
            && commandBytes(COMMAND_RESET).equals([0x03, 0x0A, 0x06, 0x00, 0x00, 0x0F]b);
    }
}
