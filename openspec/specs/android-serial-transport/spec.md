# android-serial-transport Specification

## Purpose
Provides reliable Android USB serial communication with ESP32 hardware devices, ensuring appropriate control line states (DTR/RTS) and safe non-blocking data transmission.

## Requirements

### Requirement: Serial Port Opening and Line Control Configuration
When opening an Android USB serial port connection to an ESP32 hardware device, the system SHALL establish valid serial line parameters and asserted control line states (DTR and RTS) without triggering hardware ROM download mode.

#### Scenario: Open port successfully on Android
- **WHEN** the application opens an `AndroidSerialPort` connected to a supported ESP32 device
- **THEN** baud rate is 115200 8N1, DTR and RTS are asserted atomically by CDC initialization, and the device remains in operational firmware execution

### Requirement: Safe Transmission Progress Without Infinite Loops
When writing data chunks to the underlying serial transport, the system SHALL detect non-positive byte progress and terminate the transmission with an error rather than hanging in an infinite loop.

#### Scenario: Write to closed or uninitialized port
- **WHEN** `SerialPort.write` is invoked while the underlying USB port is null or returns 0 written bytes
- **THEN** the write operation fails immediately with an error or exception without infinite retries

### Requirement: Receive Buffer Lifecycle Management
The system SHALL reset the receive buffer whenever a serial transport connection is opened or closed to avoid stale packet contamination.

#### Scenario: Buffer reset on open and close
- **WHEN** `AndroidSerialPort.open()` or `AndroidSerialPort.close()` is executed
- **THEN** the internal receive buffer is cleared of all residual bytes
