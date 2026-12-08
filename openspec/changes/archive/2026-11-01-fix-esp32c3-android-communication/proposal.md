# Proposal

## Why

When connecting to ESP32-C3 devices via USB on Android, the SDK detects the device and prompts for USB authorization, but subsequent communication fails immediately without responses. This occurs because Android's USB CDC driver does not configure the serial line parameters or assert the DTR/RTS control signals required by ESP32-C3's native USB Serial/JTAG hardware. Furthermore, zero-byte writes lead to infinite loops, and unhandled exceptions in the example app silently abort execution.

## What Changes

- Configure `AndroidSerialPort` upon opening to set serial port parameters (baud rate 115200, 8 data bits, 1 stop bit, no parity, no flow control) and explicitly assert DTR and RTS lines (`setDTR(true)`, `setRTS(true)`).
- Clear the receive buffer upon opening and closing `AndroidSerialPort`.
- Prevent infinite loops in `SerialPort.write` by failing or throwing when `directWrite` returns non-positive progress (e.g., when the port is closed or uninitialized).
- Enhance error handling and diagnostic logging in the example application to capture and surface connection and timeout errors on the UI.

## Capabilities

### New Capabilities
- `android-serial-transport`: Manages USB serial port lifecycle, hardware line control states (DTR/RTS), and transmission handling for ESP32 devices on Android.

### Modified Capabilities
<!-- None: No existing specs in the project. -->

## Impact

- `lib/src/serial_port/android_serial_port.dart`: Adds port parameter configuration, DTR/RTS activation, and buffer clearing on open/close.
- `lib/src/serial_port/serial_port.dart`: Fixes the write loop to handle zero-byte returns safely.
- `example/lib/main.dart`: Adds comprehensive `try-catch` blocks and user-facing error logging.
