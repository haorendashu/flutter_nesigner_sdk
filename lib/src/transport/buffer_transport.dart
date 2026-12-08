import 'dart:typed_data';

import 'package:flutter_nesigner_sdk/src/transport/transport.dart';
import 'package:flutter_nesigner_sdk/src/utils/crc_util.dart';

abstract class BufferTransport extends Transport {
  Uint8List _receiveBuffer = Uint8List(0); // 接收缓冲区

  int get bufferLength => _receiveBuffer.length;

  static const _validResponseTypes = <int>{
    0, // PING
    1, // NOSTR_GET_PUBLIC_KEY
    2, // NOSTR_SIGN_EVENT
    3, // NOSTR_GET_RELAYS
    4, // NOSTR_NIP04_ENCRYPT
    5, // NOSTR_NIP04_DECRYPT
    6, // NOSTR_NIP44_ENCRYPT
    7, // NOSTR_NIP44_DECRYPT
    11, // ECHO
    12, // UPDATE_KEY
    13, // REMOVE_KEY
    14, // GET_TEMP_PUBKEY
  };

  void receiveData(void onData(Uint8List event),
      {Function? onError, void onDone()?, bool? cancelOnError});

  @override
  void listen(void onData(Uint8List event),
      {Function? onError, void onDone()?, bool? cancelOnError}) {
    receiveData(
      (data) {
        _receiveBuffer = Uint8List.fromList([..._receiveBuffer, ...data]);

        while (_receiveBuffer.length >= Transport.PREFIX_LENGTH) {
          // 1. 快速检查帧头有效性：
          // type 必须是 16 位大端整型，高字节为 0，低字节在合法响应集合内
          final typeHigh = _receiveBuffer[0];
          final typeLow = _receiveBuffer[1];
          if (typeHigh != 0 || !_validResponseTypes.contains(typeLow)) {
            // 当前字节不是合法帧头，丢弃 1 字节向前滑动
            _receiveBuffer = _receiveBuffer.sublist(1);
            continue;
          }

          // 2. 检查结果字段 (offset 18..20) 的高字节是否为 0
          if (_receiveBuffer[18] != 0) {
            _receiveBuffer = _receiveBuffer.sublist(1);
            continue;
          }

          // 3. 检查数据长度头 (offset 68..72)
          final headerBytes = _receiveBuffer.sublist(
              Transport.PREFIX_LENGTH - 4, Transport.PREFIX_LENGTH);
          final totalLen =
              ByteData.sublistView(headerBytes).getUint32(0, Endian.big);

          // 保护机制：如果解析出的负载长度超过最大合理范围（4096字节），说明未对齐
          if (totalLen > 4096) {
            _receiveBuffer = _receiveBuffer.sublist(1);
            continue;
          }

          // 计算完整帧长度
          final fullFrameLength =
              Transport.PREFIX_LENGTH + totalLen + Transport.CRC_LENGTH;

          // 检查是否收到完整帧
          if (_receiveBuffer.length < fullFrameLength) {
            // 帧头合法，但当前数据尚未收全，等待后续分包
            return;
          }

          // 提取候选帧数据
          final frameData = _receiveBuffer.sublist(0, fullFrameLength);

          // 校验 CRC16
          final crcData = frameData.sublist(0, frameData.length - 2);
          final calculatedCrc = CRCUtil.crc16Calculate(crcData);
          final receivedCrc = ByteData.sublistView(
                  frameData, frameData.length - 2)
              .getUint16(0, Endian.big);

          if (receivedCrc != calculatedCrc) {
            // CRC 不匹配，说明不是有效的帧起始，滑动窗口丢弃 1 字节
            _receiveBuffer = _receiveBuffer.sublist(1);
            continue;
          }

          // 确认是完整且校验正确的有效帧，移出缓冲区并触发回调
          _receiveBuffer = _receiveBuffer.sublist(fullFrameLength);
          onData(frameData);
        }
      },
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  void clearBuffer() {
    _receiveBuffer = Uint8List(0);
  }
}
