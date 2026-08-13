# ArduRover 4.6.3 + VESC UART (SpeedyBee F405 V3)

Готовый комплект для лодки: кастомный **ArduRover 4.6.3** с телеметрией Flipsky/VESC по UART6 и экраном на **Radiomaster TX12** (EdgeTX).

Мотор управляется **только PWM**. UART — только телеметрия.

## Состав

| Папка / файл | Назначение |
|---|---|
| `01_FIRMWARE` | `.apj` / `.hex` / `.bin` для SpeedyBee F405 V3 |
| `02_PARAMS` | параметры Mission Planner (VESC + ELRS) |
| `03_SCRIPTS_TX12` | Lua-экраны под 3S/4S/6S LiPo, 12S/24S LiFePO4, 20S Li-ion |
| `INSTRUKCIYA_Mission_Planner.docx` | что включать в Mission Planner |

## Быстрый старт

1. Прошейте `01_FIRMWARE/ArduRover_4.6.3_SpeedyBeeF405V3_VESC_UART.apj` (или `.hex` через DFU).
2. Загрузите `02_PARAMS/boat_speedybeef4v3.param` или overlay `vesc_speedybeef4v3.param`.
3. Обязательно: `SERIAL6_PROTOCOL=60`, `RC_OPTIONS` с битом **+256** (в merge уже `8480`).
4. Скопируйте `vesc.lua` из нужной папки батареи в `SCRIPTS/TELEMETRY/` на TX12.

## Подключение VESC

```
VESC TX → SpeedyBee R6
VESC RX → SpeedyBee T6
GND     → GND
```

ELRS RX → UART2 (`SERIAL2_PROTOCOL=23`).

## TX12

Скрипт читает CRSF custom telem `0x80` / subtype `0xF3` (не «Discover sensors»).  
На экране: BAT%, фазный ток, пик MAX, RPM.
