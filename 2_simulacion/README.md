# Simulación (Active-HDL)

`tb_sistema_principal.v` es un testbench **autoverificable**: simula la app por UART y los sensores, revisa 40 resultados en 17 escenarios y al final imprime cuántos errores hubo.

Para que la simulación sea rápida usa parámetros escalados (la lógica es la misma):

| Parámetro | En la tarjeta | En el testbench |
| --- | --- | --- |
| Reloj | 50 MHz | 1 MHz |
| Ciclos por bit de UART | 434 | 10 |
| 1 segundo | 50 000 000 ciclos | 4 000 ciclos |
| Filtro de sensores | 50 ms | 20 ciclos |

## Pasos

1. En Active-HDL crea un diseño y agrega los 12 archivos de `../1_fpga_quartus/` y `tb_sistema_principal.v`.
2. Compila todo. Top-level: **`tb_sistema_principal`**.
3. Inicializa la simulación, agrega las señales a la forma de onda y ejecuta `run -all`.
4. En la consola debe aparecer **`TODAS LAS PRUEBAS PASARON`**.

## Escenarios

1. Apartar C1 · 2. Otro usuario intenta C1 (X1O) · 3. Segundo lugar del mismo usuario (X2U) · 4. Apartar C4 (X4B) ·
5. Llega el titular y se identifica · 6. Se mete otro auto: alerta y atención de seguridad · 7. La reserva vence a los 30 s ·
8. Nadie se identifica en 10 s: alerta · 9. El auto se va sin identificarse · 10. Lugar libre sin reserva ·
11. Ambulancia en C4 · 12. Auto particular en C4: alerta · 13. Ambulancia en lugar apartado (prioridad) ·
14. Cancelaciones · 15. Contador de entrada y salida · 16. Comandos con switches y KEY1 · 17. Comando S.

## Evidencias

Guarda en [`evidencias/`](evidencias) la captura de la consola y de la forma de onda.
