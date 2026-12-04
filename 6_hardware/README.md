# Hardware

![Esquemático](esquematico_protoboards_anodo_comun.png)

## Lista de materiales

| Cantidad | Componente |
| --- | --- |
| 1 | Tarjeta Terasic DE10-Lite (Intel MAX 10, 10M50DAF484C7G) |
| 1 | ESP32 DevKit (ESP32-WROOM-32) |
| 6 | Sensor infrarrojo reflectivo TCRT5000 |
| 4 | LED RGB de 5 mm, ánodo común |
| 6 | Resistencia de 150 Ω (LED infrarrojo de cada sensor) |
| 6 | Resistencia de 10 kΩ (pull-up de cada fototransistor) |
| 4 | Resistencia de 220 Ω (rojo) |
| 8 | Resistencia de 100 Ω (verde y azul) |
| 2 | Protoboard |
| — | Cables jumper, 2 cables USB, celular Android |

## Alimentación

| Pin JP1 | Uso |
| --- | --- |
| 29 (3.3 V) | Riel + de ambas protoboards |
| 12 (GND) | Riel − (GND común con el ESP32) |

## Sensores TCRT5000 (salida activa en bajo)

```
riel + ── 150 Ω ── ánodo (ojo azul)        cátodo (ojo azul) ── riel −
riel + ── 10 kΩ ──┬── colector (ojo negro)   emisor (ojo negro) ── riel −
                  └── pin de la FPGA
```

| Sensor | C1 | C2 | C3 | C4 (ambulancias) | Entrada | Salida |
| --- | --- | --- | --- | --- | --- | --- |
| Pin JP1 | 1 | 2 | 3 | 4 | 5 | 6 |

## LEDs RGB de ánodo común (pata larga a 3.3 V)

| Cajón | Rojo (220 Ω) | Verde (100 Ω) | Azul (100 Ω) |
| --- | --- | --- | --- |
| C1 | pin 13 | pin 14 | pin 15 |
| C2 | pin 16 | pin 17 | pin 18 |
| C3 | pin 19 | pin 20 | pin 21 |
| C4 | pin 22 | pin 23 | pin 24 |

## ESP32

| ESP32 | Pin JP1 |
| --- | --- |
| GPIO16 (RX2) | 8 (TX de la FPGA) |
| GPIO17 (TX2) | 7 (RX de la FPGA) |
| GND | GND común |
