# Reporte (LaTeX)

Misma estructura que los reportes de práctica del curso: encabezado con `fancyhdr`, resumen, cuerpo a dos columnas (`multicol`) y referencias con `thebibliography`.

## Compilar en Overleaf

1. En [overleaf.com](https://www.overleaf.com): **New Project → Upload Project** y sube el zip de esta carpeta (`main.tex` y `figuras/`).
2. Compilador **pdfLaTeX** y **Recompile**.

## Cómo llenarlo

- Lo que sale en **rojo** es lo pendiente: borra cada `\escribe{...}` y escribe tu texto en su lugar.
- `\pend` marca datos de tablas por llenar (recursos de Quartus y latencias medidas).
- Faltan estas imágenes en `figuras/` (mientras no estén, aparece un recuadro):
  - `fig_quartus_rtl.png`: RTL Viewer de Quartus.
  - `fig4_simulacion.png`: captura de Active-HDL.
  - `fig5_prototipo.jpg`: foto del prototipo.
  - `fig6_layout_completo.png`: Magic con el chip completo.
  - `fig7_layout_detalle.png`: Magic con celdas expandidas.

Las figuras 1 y 2 se generaron a partir de los SVG en `figuras/fuentes_svg/`.
