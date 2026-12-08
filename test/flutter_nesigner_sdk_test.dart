import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_nesigner_sdk/flutter_nesigner_sdk.dart';

class MockSerialPort extends SerialPort {
  final int Function(Uint8List bytes) onDirectWrite;

  MockSerialPort(this.onDirectWrite);

  @override
  Future<int> directWrite(Uint8List bytes) async => onDirectWrite(bytes);

  @override
  int? get busNumber => null;

  @override
  Future<bool> close() async => true;

  @override
  String? get description => null;

  @override
  int? get deviceNumber => null;

  @override
  bool get isOpen => true;

  @override
  String? get macAddress => null;

  @override
  String? get manufacturer => null;

  @override
  String? get name => 'mock';

  @override
  Future<bool> open() async => true;

  @override
  int? get productId => null;

  @override
  String? get productName => null;

  @override
  void receiveData(void Function(Uint8List event) onData,
      {Function? onError, void Function()? onDone, bool? cancelOnError}) {}

  @override
  String? get serialNumber => null;

  @override
  int get transport => 0;

  @override
  int? get vendorId => null;
}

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

  group('SerialPort Write Safety Tests', () {
    test('write succeeds when directWrite writes full chunks', () async {
      final port = MockSerialPort((bytes) => bytes.length);
      final written = await port.write(Uint8List.fromList([1, 2, 3]));
      expect(written, equals(3));
    });

    test('write throws StateError when directWrite returns 0', () async {
      final port = MockSerialPort((bytes) => 0);
      expect(
        () async => await port.write(Uint8List.fromList([1, 2, 3])),
        throwsA(isA<StateError>()),
      );
    });

    test('write throws StateError when directWrite returns negative', () async {
      final port = MockSerialPort((bytes) => -1);
      expect(
        () async => await port.write(Uint8List.fromList([1, 2, 3])),
        throwsA(isA<StateError>()),
      );
    });
  });

  group('BufferTransport Resynchronization & Safety Tests', () {
    test('clearBuffer safely clears populated buffer without throwing', () {
      final transport = TestBufferTransport();
      transport.listen((event) {});
      transport.feed(Uint8List.fromList([1, 2, 3, 4, 5]));
      expect(transport.bufferLength, equals(5));

      expect(() => transport.clearBuffer(), returnsNormally);
      expect(transport.bufferLength, equals(0));
    });

    test('recovers and parses valid frame when preceded by dirty bootloader data', () {
      final transport = TestBufferTransport();
      final receivedFrames = <Uint8List>[];
      transport.listen((event) {
        receivedFrames.add(event);
      });

      // Construct a valid frame
      final payload = Uint8List.fromList([10, 20, 30, 40]);
      final validFrame = buildValidFrame(payload);

      // Prepend ASCII boot log bytes (simulating ESP-ROM output)
      final dirtyBootLog = Uint8List.fromList(
          'ESP-ROM:esp32c3-api1-20210207 Build:Feb  7 2021 rst:0x1 boot:0xc\r\n'
              .codeUnits);
      final combinedStream =
          Uint8List.fromList([...dirtyBootLog, ...validFrame]);

      transport.feed(combinedStream);

      expect(receivedFrames.length, equals(1));
      expect(receivedFrames.first.length, equals(validFrame.length));
      expect(receivedFrames.first, equals(validFrame));
      expect(transport.bufferLength, equals(0));
    });
  });
}

class TestBufferTransport extends BufferTransport {
  void Function(Uint8List event)? _onData;

  @override
  void receiveData(void Function(Uint8List event) onData,
      {Function? onError, void Function()? onDone, bool? cancelOnError}) {
    _onData = onData;
  }

  void feed(Uint8List data) {
    if (_onData != null) {
      _onData!(data);
    }
  }

  @override
  Future<bool> close() async => true;

  @override
  Future<int> directWrite(Uint8List bytes) async => bytes.length;

  @override
  bool get isOpen => true;

  @override
  Future<bool> open() async => true;

  @override
  Future<int> write(Uint8List bytes) async => bytes.length;
}

Uint8List buildValidFrame(Uint8List payload) {
  final header = ByteData(4)..setUint32(0, payload.length, Endian.big);
  final packet =
      Uint8List(Transport.PREFIX_LENGTH + payload.length + Transport.CRC_LENGTH);
  packet.setRange(Transport.PREFIX_LENGTH - 4, Transport.PREFIX_LENGTH,
      header.buffer.asUint8List());
  packet.setRange(
      Transport.PREFIX_LENGTH, Transport.PREFIX_LENGTH + payload.length, payload);

  final crcData = Uint8List.view(packet.buffer, 0, packet.length - 2);
  final crc = CRCUtil.crc16Calculate(crcData);
  packet[packet.length - 2] = (crc >> 8) & 0xFF;
  packet[packet.length - 1] = crc & 0xFF;
  return packet;
}
