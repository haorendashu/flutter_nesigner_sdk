# Tasks

## 1. Android Serial Port Line State & Lifecycle

- [x] 1.1 In `lib/src/serial_port/android_serial_port.dart`, configure port parameters (115200 baud, 8 data bits, 1 stop bit, no parity, flow control off) upon `port.open()`.
- [x] 1.2 In `lib/src/serial_port/android_serial_port.dart`, assert `setDTR(true)` and `setRTS(true)` upon successful port opening to establish native CDC communication with ESP32-C3.
- [x] 1.3 In `lib/src/serial_port/android_serial_port.dart`, call `clearBuffer()` in both `open()` and `close()` to prevent stale packet contamination.

## 2. Serial Port Write Loop Safety

- [x] 2.1 In `lib/src/serial_port/serial_port.dart`, add a guard in `SerialPort.write()` to throw `StateError` when `written <= 0`, preventing infinite execution loops when port writes stall.
- [x] 2.2 In `test/flutter_nesigner_sdk_test.dart`, add unit tests verifying that `SerialPort.write()` terminates cleanly with an error when `directWrite()` returns 0 or negative values.

## 3. Example Application Error Handling & Logging

- [x] 3.1 In `example/lib/main.dart`, wrap async operations (`espService.start()`, `espService.echo()`, and signing requests) with `try-catch` blocks that pipe exceptions to `printLog()`.
- [x] 3.2 In `example/lib/main.dart`, add explicit logs indicating port opening status, timeout events, and failure reasons.

## 4. Verification

- [x] 4.1 Run `dart analyze` to ensure no lint or static analysis issues are introduced across the SDK and example.
- [x] 4.2 Run test suite to verify device identification and write safety tests pass.

## 5. Packet Synchronization, Buffer Safety & ESP32-C3 Timeout Fix

- [x] 5.1 Fix `clearBuffer()` in `lib/src/transport/buffer_transport.dart`: replace `_receiveBuffer.clear()` with `_receiveBuffer = Uint8List(0)` to prevent `UnsupportedError: Cannot remove from a fixed-length list`.
- [x] 5.2 Implement sliding-window frame synchronization in `lib/src/transport/buffer_transport.dart`: discard stray bytes when `totalLen > 65536` or CRC fails, preventing bootloader ASCII logs from permanently wedging the receive buffer.
- [x] 5.3 In `lib/src/serial_port/android_serial_port.dart`, streamline initialization (avoid rapid repetitive line coding control transfers) and add raw RX/TX instrumentation.
- [x] 5.4 In `example/lib/main.dart`, add a post-open stabilization delay (1500ms) and buffer flush before sending `echo`, and pipe diagnostic information to `printLog()`.
- [x] 5.5 In `test/flutter_nesigner_sdk_test.dart`, add unit tests for `BufferTransport` sliding window resynchronization with dirty boot data and `clearBuffer()`.
- [x] 5.6 Run tests, static analysis, and verify build.

## 6. Connection Lifecycle, Download Mode Prevention & Reconnection Safety

- [x] 6.1 In `lib/src/serial_port/android_serial_port.dart`, manage `StreamSubscription` lifecycle on close and remove separate `setDTR(true)` / `setRTS(true)` calls that arm ESP32-C3 hardware download mode (`DTR=1, RTS=0`).
- [x] 6.2 In `example/lib/main.dart`, retain open service/port in widget state across test runs and remove premature `espService.stop()` from `test()`, eliminating process crashes and facilitating immediate consecutive executions.
- [x] 6.3 Run tests, static analysis, and rebuild example app.
