# Layout con OpenLane (SkyWater SKY130)

El sistema se llevó de RTL a layout (GDSII) con **OpenLane 1.1.1**, PDK **SKY130 (sky130B)** y la biblioteca **sky130_fd_sc_hd**.

## Archivos

| Archivo | Qué es |
| --- | --- |
| `estacionamiento/config.json`, `config.tcl` | Configuración: `DESIGN_NAME = estacionamiento_asic`, reloj `clk` de 20 ns, `FP_CORE_UTIL = 40` |
| `estacionamiento/src/estacionamiento_asic.v` | Top del chip: igual que `sistema_principal`, pero con el bus GPIO separado en entradas y salidas, sin buzzer y sin valores iniciales en registros |
| `estacionamiento/src/*.v` | Los otros 11 módulos, sin cambios |
| `tb_estacionamiento_asic.v` | El mismo testbench, adaptado al top del chip |
| `resultados/` | Reportes y capturas de la corrida |

## Cómo correrlo

```
cp -r estacionamiento ~/OpenLane/designs/
cd ~/OpenLane
make mount
./flow.tcl -design estacionamiento -tag prueba1
```

Para ver el layout (dentro del contenedor):

```
cd designs/estacionamiento/runs/prueba1/results/final/mag
magic estacionamiento_asic.mag
```

## Resultados (corrida `prueba1`)

| Métrica | Resultado |
| --- | --- |
| Área del dado | 0.111 mm² |
| Celdas después de síntesis | 3,932 |
| Redes | 4,672 |
| Reloj | 50 MHz (20 ns) |
| WNS / TNS con parásitos | 0 ns / 0 ns |
| DRC (Magic) | 0 violaciones |
| LVS (Netgen) | Limpio |
| Antena | 0 violaciones |
