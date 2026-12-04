# ESP32 (Arduino IDE)

El ESP32 es solo el **puente** entre la FPGA y la app: no toma decisiones.

- Crea la red WiFi `Estacionamiento-Hospital` (clave `hospital123`, IP `192.168.4.1`).
- Atiende a la app en `GET /api/app/estado?id=05&desde=12` y `GET /api/app/accion?accion=...`.
- Traduce las acciones a comandos UART para la FPGA (`R`, `C`, `V`, `K`, `S`) e interpreta sus mensajes (`E`, `A`, `T`, `X`, `P`).
- Guarda los vehículos registrados (placas, color, modelo, nombre) en su memoria flash.

## Conexiones

| ESP32 | DE10-Lite (header JP1) |
| --- | --- |
| GPIO16 (RX2) | Pin 8, `GPIO[7]`, TX de la FPGA |
| GPIO17 (TX2) | Pin 7, `GPIO[6]`, RX de la FPGA |
| GND | GND común |

El ESP32 se alimenta por su USB.

## Pasos

1. Arduino IDE con el paquete de placas **esp32** (Espressif). Placa: **ESP32 Dev Module**. No necesita librerías extra.
2. Abre `servidor_estacionamiento_esp32/servidor_estacionamiento_esp32.ino` y súbelo.
3. Monitor Serie a 115200: muestra `-> FPGA:` y `<- FPGA:` con cada mensaje.
   - Puedes escribir comandos a mano (`S`, `R105`…).
   - `BORRAR` elimina los vehículos registrados.

Para conectarlo a una red existente en lugar de crear la suya: `CREAR_RED_PROPIA = false` y llena `WIFI_SSID` y `WIFI_PASSWORD`.
