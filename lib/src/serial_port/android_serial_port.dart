import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_nesigner_sdk/flutter_nesigner_sdk.dart';
import 'package:usb_serial/usb_serial.dart';

import '../utils/hex_util.dart';

class AndroidSerialPort extends SerialPort {
  UsbDevice device;

  UsbPort? _usbPort;
  StreamSubscription<Uint8List>? _subscription;

  AndroidSerialPort(this.device);

  static Future<List<SerialPort>> getNesignerPorts() async {
    if (!Platform.isAndroid) {
      return [];
    }

    List<SerialPort> nesignerPorts = [];
    var devices = await UsbSerial.listDevices();
    for (var device in devices) {
      if (BaseSerialPort.isNesignerPort(device.vid, device.pid)) {
        SerialPort nesignerPort = AndroidSerialPort(device);
        nesignerPorts.add(nesignerPort);
      }
    }
    return nesignerPorts;
  }

  @override
  Future<bool> open() async {
    clearBuffer();
    var port = await device.create();
    if (port != null) {
      var openResult = await port.open();
      if (openResult) {
        _usbPort = port;
      }
      return openResult;
    }

    return false;
  }

  @override
  int? get busNumber => -1;

  @override
  Future<bool> close() async {
    if (_subscription != null) {
      try {
        await _subscription!.cancel();
      } catch (_) {}
      _subscription = null;
    }
    if (_usbPort != null) {
      try {
        await _usbPort!.close();
      } catch (e) {
        print("AndroidSerialPort close error: $e");
      }
      _usbPort = null;
      print("Base serial port close");
    }
    clearBuffer();
    return true;
  }

  @override
  String? get description => device.toString();

  @override
  int? get deviceNumber => device.deviceId;

  @override
  bool get isOpen => _usbPort != null ? true : false;

  @override
  String? get macAddress => "Unimplemented";

  @override
  String? get manufacturer => device.manufacturerName;

  @override
  String? get name => device.deviceName;

  @override
  int? get productId => device.pid;

  @override
  String? get productName => device.productName;

  @override
  void receiveData(void Function(Uint8List event) onData,
      {Function? onError, void Function()? onDone, bool? cancelOnError}) {
    if (_usbPort != null && _usbPort!.inputStream != null) {
      _subscription?.cancel();
      _subscription = _usbPort!.inputStream!.listen(
        (chunk) {
          print("AndroidSerialPort RX: ${chunk.length} bytes: ${HexUtil.bytesToHex(chunk)}");
          onData(chunk);
        },
        onError: onError,
        onDone: onDone,
        cancelOnError: cancelOnError,
      );
    }
  }

  @override
  String? get serialNumber => device.serial;

  @override
  int get transport => SerialPortTransport.usb;

  @override
  int? get vendorId => device.vid;

  @override
  Future<int> directWrite(Uint8List bytes) async {
    if (_usbPort == null) {
      return 0;
    }

    print("AndroidSerialPort TX: ${bytes.length} bytes");
    await _usbPort!.write(bytes);
    return bytes.length;
  }
}
