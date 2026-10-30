import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_nesigner_sdk/flutter_nesigner_sdk.dart';

void main() {
  group('Nesigner Device Identification Tests', () {
    test('ESP32-S3 and ESP32-P4 supported', () {
      expect(UsbTransport.isSupportedDevice(0x2323, 0x3434), isTrue);
      expect(BaseSerialPort.isNesignerPort(0x2323, 0x3434), isTrue);
    });

    test('ESP32-C3, ESP32-C5, ESP32-C6 supported', () {
      expect(UsbTransport.isSupportedDevice(0x303a, 0x1001), isTrue);
      expect(BaseSerialPort.isNesignerPort(0x303a, 0x1001), isTrue);
    });

    test('Unsupported or null device ignored', () {
      expect(UsbTransport.isSupportedDevice(0x1234, 0x5678), isFalse);
      expect(BaseSerialPort.isNesignerPort(0x1234, 0x5678), isFalse);
      expect(BaseSerialPort.isNesignerPort(null, null), isFalse);
      expect(BaseSerialPort.isNesignerPort(0x2323, null), isFalse);
    });
  });
}
