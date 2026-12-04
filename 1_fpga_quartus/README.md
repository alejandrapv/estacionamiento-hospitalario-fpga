# FPGA (Quartus Prime Lite, DE10-Lite)

## Archivos

| Archivo | Función |
| --- | --- |
| `sistema_principal.v` | **Top level**: conecta todos los módulos, base de tiempo de 8 Hz, reset, displays |
| `sensor_cajon.v` | Sincronizador de 2 flip-flops y filtro de 50 ms para sensores y KEY1 |
| `contador_bidireccional.v` | Autos dentro y lugares libres (sensores de entrada y salida) |
| `estado_cajon.v` | Máquina de estados de cada cajón: Disponible, Reservado, Verificando, Ocupado, Alerta |
| `temporizador_30s.v` | Cuenta regresiva de la reserva |
| `control_reservas.v` | Acepta o rechaza reservas y cancelaciones (motivos I, B, O, U, C) |
| `verificador_acceso.v` | Compara el ID que se identifica con el titular o con el de ambulancia |
| `control_led_rgb.v` | Color del LED según el estado |
| `uart_rx_tx.v` | UART 8N1 a 115200 baudios |
| `decodificador_comandos.v` | Interpreta los comandos R, C, V, K, S |
| `generador_mensajes.v` | Envía E, A, T, X, P a la app con banderas pendientes y prioridad |
| `decodificador_7seg.v` | Displays de 7 segmentos |
| `pines_DE10_Lite.tcl` | Asignación de los 107 pines (estándar 3.3-V LVTTL) |

## Pasos

1. Quartus: **File → New Project Wizard**. Dispositivo **10M50DAF484C7G** (MAX 10).
2. Agrega los 12 archivos `.v`. Top-level entity: **`sistema_principal`**.
3. Copia `pines_DE10_Lite.tcl` a la carpeta del proyecto y ejecútalo con **Tools → Tcl Scripts… → Run**
   (o en la Tcl Console: `source pines_DE10_Lite.tcl`).
4. **Processing → Start Compilation**.
5. **Tools → Programmer**: carga `output_files/sistema_principal.sof` (temporal) o el `.pof` (queda grabado).

## Parámetros

| Parámetro | Valor | Uso |
| --- | --- | --- |
| `CLK_HZ` | 50 000 000 | Reloj de la tarjeta |
| `BAUD` | 115 200 | UART con el ESP32 |
| `SEG_RESERVA` | 30 | Segundos de reserva |
| `SEG_VERIFICACION` | 10 | Segundos para identificarse |
| `ANODO_COMUN` | 1 | LEDs RGB de ánodo común (0 para cátodo común) |

## Controles en la tarjeta (funciona sin app)

| Control | Función |
| --- | --- |
| SW9-8 | 00 apartar · 01 identificarse · 10 cancelar · 11 atender |
| SW7-2 | ID de usuario (111111 = ambulancia FF) |
| SW1-0 | Cajón (00 = C1 … 11 = C4) |
| KEY1 / KEY0 | Ejecutar / reset |
| HEX5 · HEX4 · HEX3 · HEX2 · HEX1-0 | Libres · autos dentro · cajón · estado (d r U o A) · segundos |
| LEDR0-3 · LEDR4-7 · LEDR8 · LEDR9 | Sensores · alertas · rechazo · lleno |

`GPIO[8]` (pin 9 del header) tiene una salida de buzzer que se dejó sin conectar: la alerta se envía a la app.
