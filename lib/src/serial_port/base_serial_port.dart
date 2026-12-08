import 'dart:async';
import 'dart:io';

import 'dart:typed_data';

import 'serial_port.dart';
import '../usb/usb_transport.dart';
import 'package:libserialport/libserialport.dart' as ls;

class BaseSerialPort extends SerialPort {
  static List<BaseSerialPort> getNesignerPorts() {
    if (Platform.isIOS) {
      return [];
    }

    List<BaseSerialPort> nesignerPorts = [];
    var ports = ls.SerialPort.availablePorts;
    for (var port in ports) {
      BaseSerialPort nesignerPort = BaseSerialPort(port);
      if (isNesignerPort(nesignerPort.vendorId, nesignerPort.productId)) {
        nesignerPorts.add(nesignerPort);
      }
    }

    return nesignerPorts;
  }

  /// Automatically filters available serial ports to find those matching nesigner devices:
  /// - ESP32-S3 / ESP32-P4 (VID: 0x2323, PID: 0x3434)
  /// - ESP32-C3 / ESP32-C5 / ESP32-C6 (VID: 0x303a, PID: 0x1001)
  static List<String> get nesignerPorts {
    if (Platform.isIOS) {
      return [];
    }

    List<String> ports = [];
    for (var name in ls.SerialPort.availablePorts) {
      try {
        final sp = ls.SerialPort(name);
        final vid = sp.vendorId;
        final pid = sp.productId;
        if (isNesignerPort(vid, pid)) {
          ports.add(name);
        }
        sp.dispose();
      } catch (_) {
        // ignore ports that cannot be opened or queried
      }
    }
    return ports;
  }

  static bool isNesignerPort(int? vid, int? pid) {
    if (vid == null || pid == null) return false;
    return UsbTransport.isSupportedDevice(vid, pid);
  }

  late ls.SerialPort sp;

  BaseSerialPort(String name) {
    sp = ls.SerialPort(name);
  }

  @override
  Future<bool> open() async {
    clearBuffer();
    var openResult = sp.open(mode: ls.SerialPortMode.readWrite);
    if (openResult) {
      sp.config = ls.SerialPortConfig()
        ..baudRate = 115200
        ..bits = 8
        ..stopBits = 1
        ..parity = ls.SerialPortParity.none
        ..setFlowControl(ls.SerialPortFlowControl.none)
        ..rts = ls.SerialPortRts.off
        ..dtr = ls.SerialPortDtr.off;
    }
    return openResult;
  }

  @override
  Future<bool> close() async {
    if (_reader != null) {
      try {
        _reader!.close();
      } catch (e) {}
      _reader = null;
    }
    if (sp.isOpen) {
      try {
        sp.config = ls.SerialPortConfig()
          ..rts = ls.SerialPortRts.off
          ..dtr = ls.SerialPortDtr.off;
      } catch (_) {}
      sp.close();
    }
    clearBuffer();
    print("Base serial port close");
    return true;
  }

  /// Reset the ESP32 chip using RTS pulse while keeping DTR off.
  /// This pulls EN low then high with GPIO9 high, cleanly rebooting into flash.
  @override
  Future<void> resetChip() async {
    if (!sp.isOpen) return;
    try {
      print("Performing chip reset via RTS/DTR...");
      // RTS on, DTR off -> EN low (reset)
      sp.config = ls.SerialPortConfig()
        ..dtr = ls.SerialPortDtr.off
        ..rts = ls.SerialPortRts.on;
      await Future.delayed(const Duration(milliseconds: 100));
      // RTS off, DTR off -> EN high with GPIO9 high (boot from flash)
      sp.config = ls.SerialPortConfig()
        ..dtr = ls.SerialPortDtr.off
        ..rts = ls.SerialPortRts.off;
      await Future.delayed(const Duration(milliseconds: 300));
      clearBuffer();
      print("Chip reset complete.");
    } catch (e) {
      print("resetChip error: $e");
    }
  }

  @override
  bool get isOpen => sp.isOpen;

  @override
  String? get name => sp.name;

  @override
  String? get description => sp.description;

  @override
  int get transport => sp.transport;

  @override
  int? get busNumber => sp.busNumber;

  @override
  int? get deviceNumber => sp.deviceNumber;

  @override
  int? get vendorId => sp.vendorId;

  @override
  int? get productId => sp.productId;

  @override
  String? get manufacturer => sp.manufacturer;

  @override
  String? get productName => sp.productName;

  @override
  String? get serialNumber => sp.serialNumber;

  @override
  String? get macAddress => sp.macAddress;

  @override
  void receiveData(void Function(Uint8List event)? onData,
      {Function? onError, void Function()? onDone, bool? cancelOnError}) {
    _reader = ls.SerialPortReader(sp);
    _reader!.stream.listen(onData,
        onError: onError, onDone: onDone, cancelOnError: cancelOnError);
  }

  ls.SerialPortReader? _reader;

  @override
  Future<int> directWrite(Uint8List bytes) async {
    var wrote = sp.write(bytes);
    // This line will cause macos not work, so we comment it out.
    // sp.flush(ls.SerialPortBuffer.output);
    return wrote;
  }
}
