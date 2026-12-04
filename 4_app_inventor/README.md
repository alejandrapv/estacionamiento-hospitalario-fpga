# App (MIT App Inventor)

`EstacionamientoHospital.aia` es el proyecto de la app Android.

## Funciones

- Registro del vehículo: placas, color, modelo, nombre y si es ambulancia. El ESP32 asigna el ID (FF para ambulancias).
- Estado de los 4 cajones con su color.
- Un botón por cajón que cambia solo: **Apartar**, **Cancelar** o **Ya llegué**.
- Avisos y panel de seguridad con alertas y el botón para atenderlas.
- Consulta el estado al ESP32 cada 1 s (`Reloj.Timer` → `WebEstado.Get` → `JsonTextDecodeWithDictionaries`).

## Instalar

1. En [ai2.appinventor.mit.edu](https://ai2.appinventor.mit.edu): **Proyectos → Importar proyecto (.aia)**.
2. **Generar → Android App (.apk)** y escanea el QR con el celular, o descarga el APK.
3. Conecta el celular a `Estacionamiento-Hospital` (clave `hospital123`), mantén la conexión aunque no tenga internet y **apaga los datos móviles**.
4. Abre la app: arriba debe decir `ESP32 ✓  FPGA ✓`.
