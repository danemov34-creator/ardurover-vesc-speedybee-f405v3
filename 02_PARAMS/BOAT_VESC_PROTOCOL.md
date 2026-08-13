# BOAT.lua ↔ ArduPilot VESC CRSF Protocol

## Architecture (keep both paths separate)

```
TX12 EdgeTX
├── Other Devices → ArduRover 4.6.3
│     └── CRSF parameter / device info interface
│           (formatVersion, etc. — NOT VESC telemetry)
│
└── Telemetry script BOAT.lua
      └── crossfireTelemetryPop()
            └── Frame 0x80 / Subtype 0xF3 / version 1
                  └── VESC VIN, currents, duty, RPM, temps, fault
```

- **Preserve** ArduPilot CRSF device discovery (`ArduRover 4.6.3` under Other Devices).
- **Do not** treat `formatVersion` (or any CRSF device parameter) as VESC data.
- **Do not** expose VESC fields as CRSF device parameters under the ArduRover menu.
- VESC UI lives only in **BOAT.lua**.

FRAME_CLASS for this vehicle: **2 (Boat)**.

## Overview

VESC UART telemetry (Flipsky / VESC `COMM_GET_VALUES`) is decoded by ArduPilot `VESC_Telem`, then forwarded to the radio over ELRS/CRSF using the **ArduPilot custom telemetry container**.

Motor control remains **PWM only**. VESC UART is **telemetry only**.

## CRSF Frame

| Field | Value |
|-------|-------|
| Frame type | `0x80` (`CRSF_FRAMETYPE_AP_CUSTOM_TELEM`) |
| Subtype (payload byte 1) | `0xF3` (`CRSF_AP_CUSTOM_TELEM_VESC`) |
| Version (payload byte 2) | `1` |
| Payload length | **24 bytes** |
| Default TX rate | **5 Hz** (high-speed RF) |
| Low-bandwidth rate | **2 Hz** |
| Stale link timeout | **1500 ms** (FC + Lua) |

Requires `RC_OPTIONS` bit **CRSF_CUSTOM_TELEMETRY** (`1 << 8` = **256**).
ELRS typically also needs bit **ELRS_420KBAUD** (`1 << 13` = **8192**).
Merged boat param uses `RC_OPTIONS=8480` (= 8192|256|32).

## Payload map (version 1)

All multi-byte fields are **big-endian**.

| Byte(s) | Field | Type | Scale / notes |
|---------|-------|------|----------------|
| 1 | subtype | uint8 | `0xF3` |
| 2 | version | uint8 | `1` |
| 3 | flags | uint8 | bit0 = VESC UART link OK; bit1 = motor temperature valid |
| 4–5 | VIN | uint16 BE | 0.1 V |
| 6–7 | INPUT_CURRENT | int16 BE | 0.1 A (battery / input) |
| 8–9 | MOTOR_CURRENT | int16 BE | 0.1 A |
| 10–11 | DUTY | int16 BE | 0.001 |
| 12–15 | ERPM | int32 BE | electrical RPM |
| 16–19 | MECHANICAL_RPM | int32 BE | `0` if `VESC_POLES` unset |
| 20–21 | MOSFET_TEMP | int16 BE | 0.1 °C |
| 22–23 | MOTOR_TEMP | int16 BE | 0.1 °C |
| 24 | FAULT_CODE | uint8 | VESC fault |

## BOAT.lua decode

```lua
local command, packet = crossfireTelemetryPop()
if command == 0x80 and packet ~= nil then
  if packet[1] == 0xF3 and packet[2] == 1 then
    -- decode bytes 3..24
  end
end
```

## Paths

```
VESC UART → UART6 (SERIAL6_PROTOCOL=60) → VESC_Telem → CRSF 0x80/0xF3 → ELRS → TX12 → BOAT.lua
ELRS RC   → UART2 (SERIAL2_PROTOCOL=23) → ArduPilot RC + CRSF device "ArduRover 4.6.3"
PWM       → steering + motor (control only)
```

## Serial protocol ID

| Port | Param | Value | Role |
|------|-------|-------|------|
| UART2 | `SERIAL2_PROTOCOL` | `23` | ELRS / CRSF RC |
| UART5 | `SERIAL5_PROTOCOL` | `-1` | unused (not VESC) |
| UART6 | `SERIAL6_PROTOCOL` | `60` | VESC UART telemetry |

`SerialProtocol_VESC = 60`. Do **not** use `50` (Mission Planner maps that to IOMCU) or `16` (ESC Telemetry).
