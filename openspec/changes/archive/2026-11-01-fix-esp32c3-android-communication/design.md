# Design

## Context

On Android, `AndroidSerialPort` utilizes the `usb_serial` package (which wraps `felHR85/UsbSerial`) to interface with USB CDC devices. While ESP32-S3 boards running TinyUSB may operate without explicit control line state management, ESP32-C3 devices rely on native silicon USB Serial/JTAG hardware controllers. These controllers monitor CDC `SET_CONTROL_LINE_STATE` (DTR and RTS signals) and line parameters (115200 8N1). Without these explicit configurations on Android, the hardware considers the host terminal absent and drops or blocks communications. See `proposal.md` for background and motivation.

## Goals / Non-Goals

**Goals:**
- Guarantee that `AndroidSerialPort.open()` configures standard UART parameters (115200 baud, 8 data bits, 1 stop bit, no parity, no flow control) and activates DTR/RTS lines.
- Ensure receive buffer hygiene by invoking `clearBuffer()` on port open and close.
- Safeguard `SerialPort.write()` against zero-byte return values from `directWrite()`, preventing infinite loops.
- Improve diagnostics in `example/lib/main.dart` by catching exceptions and printing failures to the test UI.

**Non-Goals:**
- Modifying the underlying 72-byte binary frame protocol or CRC-16 calculation.
- Rewriting or replacing third-party dependencies (`usb_serial` or `flutter_libserialport`).
- Modifying ESP32 firmware code.

## Decisions

### Decision 1: Explicit Line and Control State Configuration in `AndroidSerialPort.open()`
After `port.open()` succeeds, the SDK will sequentially call:
1. `port.setPortParameters(115200, UsbPort.DATABITS_8, UsbPort.STOPBITS_1, UsbPort.PARITY_NONE)`
2. `port.setFlowControl(UsbPort.FLOW_CONTROL_OFF)`
3. `port.setDTR(true)`
4. `port.setRTS(true)`

*Rationale*: This matches the initialization behavior implemented in `BaseSerialPort` (Desktop via `libserialport`) and ensures that ESP32-C3's native CDC-ACM peripheral detects an active host terminal.

*Alternatives considered*:
- Leaving DTR/RTS untouched (status quo, fails on C3).
- Setting only DTR: While DTR indicates host readiness, ESP-IDF hardware logic behaves most reliably with both lines set high for normal operation.

### Decision 2: Guard Against Zero-Byte Returns in `SerialPort.write()`
In `SerialPort.write()`, check if `written <= 0` during the chunk transmission loop. If `written <= 0`, throw a `StateError` or abort immediately:
```dart
if (written <= 0) {
  throw StateError("SerialPort write failed: zero or negative bytes written (port may be closed).");
}
```

*Rationale*: Currently, when `directWrite()` returns `0` (e.g. `_usbPort == null`), `chunkWritten` never increments, causing an uninterruptible infinite loop that freezes the Dart event loop.

### Decision 3: Comprehensive Error Handling in Example App
Wrap asynchronous SDK calls (`espService.start()`, `espService.echo()`, and crypto operations) in `example/lib/main.dart` with `try-catch` blocks that route error strings to `printLog()`.

*Rationale*: Prevents silent failures on Android where unhandled exceptions terminate the test Future without visual feedback.

## Risks / Trade-offs

- **[Risk: ESP32 Hardware Reset on DTR Toggle]** → Certain sequences of DTR/RTS toggles (e.g., RTS=1, DTR=0) can trigger hardware resets in native USB Serial/JTAG.
  *Mitigation*: Set `setDTR(true)` and `setRTS(true)` promptly and avoid toggling RTS high while DTR is low.
- **[Risk: Write Failure on Disconnection]** → Abruptly disconnecting the USB cable mid-write could cause `directWrite()` to throw or return 0.
  *Mitigation*: The zero-progress guard ensures the Future throws cleanly rather than spinning indefinitely.

## Phase 2: Echo Timeout & Buffer Resynchronization Design

### Root Cause Analysis of Echo Timeout
1. **`clearBuffer()` Runtime Exception**: `_receiveBuffer.clear()` was called on a `Uint8List`, which is a fixed-length list in Dart. Calling `.clear()` threw `UnsupportedError: Cannot remove from a fixed-length list`, breaking buffer clearing logic and error cleanup.
2. **Buffer Desynchronization from ESP32-C3 Boot Logs**: When ESP32-C3 opens or resets, the ROM bootloader outputs ASCII boot logs to the native USB Serial/JTAG port. Without magic packet sync bytes, `BufferTransport` interpreted offset 68..72 of the boot text as a 32-bit `totalLen` (often > 1 GB). Because `_receiveBuffer.length < fullFrameLength`, `BufferTransport` was permanently wedged and never dispatched the subsequent valid response.
3. **Premature Transmission during Bootup**: USB connection triggers MCU reset on development boards. `example/lib/main.dart` transmitted `echo` within 10 milliseconds of port opening, while the ESP32-C3 was still booting FreeRTOS, dropping the initial packet.
4. **CDC Parameter Overwriting**: Rapid consecutive calls to `setPortParameters` triggered multiple `GET_LINE_CODING` / `SET_LINE_CODING` control transfers that are redundant with `felHR85:openCDC()`'s default 115200 8N1 setup and risk stalling hardware endpoints.

### Solution Architecture
1. **Fixed-Length List Safety**: Replace `_receiveBuffer.clear()` with `_receiveBuffer = Uint8List(0)`.
2. **Sliding-Window Self-Synchronization**: In `BufferTransport`, validate that `totalLen <= 65536`. When a full candidate frame arrives, verify its CRC16. If `totalLen` is absurd or CRC fails, advance the buffer by 1 byte (`_receiveBuffer = _receiveBuffer.sublist(1)`) to resynchronize on the actual frame boundary.
3. **Boot Stabilization**: Add a 1500ms delay and buffer clear in `example/lib/main.dart` after starting the service, allowing the ESP32-C3 to complete its boot sequence before sending requests.
4. **Diagnostic Telemetry**: Expose raw TX and RX chunk logging to verify data transmission and reception directly in the UI.
