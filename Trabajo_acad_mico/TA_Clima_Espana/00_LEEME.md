# ¿Se está calentando España? 1961–2025

Trabajo académico de **Visualización (14022)** · Grado en Ciencia de Datos · Universitat Politècnica de València · Curso 2026-27.

**Pregunta.** ¿Se está calentando España? ¿Es igual en todo el territorio? ¿Cómo se nota en el día a día?

**Respuesta corta.** Sí. La España peninsular está 1,1 °C más cálida en 1996–2025 que en 1961–1990. El calentamiento es significativo en 38 de los 39 observatorios analizados, es mayor en verano, y las noches tropicales casi se han duplicado.

**Datos.** NOAA NCEI, *Global Historical Climatology Network–Daily* (GHCN-D): observaciones diarias de los observatorios principales de AEMET, 1961–2025.

---

## Entregables

| Entregable | Archivo | Cómo abrirlo |
|---|---|---|
| Memoria (las siete fases) | `memoria/memoria.pdf` | Cualquier lector de PDF. |
| Dashboard en R (plotly + ggplot2) | `dashboard_R/dashboard_clima.html` | Doble clic: se abre en el navegador, sin conexión y sin instalar nada (el HTML lleva todo dentro). |
| Dashboard en Tableau | `tableau/clima_espana.twbx` | Tableau Desktop o Tableau Public (el paquete incluye los datos). |
| Vídeo (storytelling) | `video/` | El guion está en `video/guion_video.md`. |

### El dashboard en R

Tiene cuatro páginas:

1. **El tablero.** La respuesta en una página: franjas de calentamiento, cuatro cifras clave y cuatro gráficos, uno por subpregunta (¿cuánto?, ¿dónde?, ¿cuándo?, ¿cómo se nota?).
2. **Tu ciudad.** Ficha, mapa, series y calendario de noches tropicales del observatorio que se elija.
3. **En movimiento.** Dos animaciones: burbujas al estilo de Hans Rosling y el mapa de la «ola roja».
4. **Datos y método.** La tabla de los 39 observatorios, que se puede ordenar, filtrar y descargar, y el método explicado.

### El dashboard en Tableau

Se abre en el panel «España» y está revisado en Tableau Desktop 2026.2. Tiene dos paneles:

1. **España.** Cifras con expresiones LOD, franjas anuales y por estación del año, barras, mapa de tendencias y diagrama de puntos de las noches tropicales, con acciones de resaltado.
2. **Tu ciudad.** Parámetro *Observatorio elegido* con acciones de parámetro desde el mapa y las series.

La guía `tableau/GUIA_TABLEAU.md` explica cada hoja y cómo construirla a mano.

---

## Estructura de la carpeta

```
TA_Clima_Espana/
├── 00_LEEME.md        este archivo
├── R/                 scripts 00–05: una fase del proceso por script
├── datos/raw/         ficheros originales de GHCN-D (sin modificar)
├── datos/procesados/  tablas limpias, indicadores, tendencias y cuaderno de decisiones del filtrado
├── dashboard_R/       dashboard_clima.Rmd → dashboard_clima.html
├── tableau/           construir_tableau.py, GUIA_TABLEAU.md, clima_espana.twbx (+ .twb y CSV)
├── video/             guion_video.md y vídeo final
└── memoria/           memoria.Rmd → memoria.pdf, figuras/
```

## Reproducir el trabajo desde cero

Hay que ejecutar estas órdenes en esta carpeta. Hacen falta:

- R 4.5 con los paquetes data.table, sf, rnaturalearth, trend, ggplot2, ggrepel, ggtext, patchwork, plotly, crosstalk, DT, flexdashboard, rmarkdown y pagedown;
- Pandoc;
- Google Chrome, para generar el PDF;
- para Tableau, Python 3 con `pip install cwtwb`.

```bash
Rscript R/01_adquisicion.R             # 1 · Adquisición: descarga GHCN-D (≈ 5 min)
Rscript R/02_formateado_filtrado.R     # 2-3 · Formateado y filtrado, con cuaderno de decisiones
Rscript R/03_minado.R                  # 4 · Minado: indicadores, anomalías y tendencias
Rscript R/04_datos_tableau.R           # tabla única para Tableau
Rscript R/05_figuras_memoria.R         # figuras estáticas de la memoria
Rscript -e "rmarkdown::render('dashboard_R/dashboard_clima.Rmd')"          # 5-7 · dashboard en R
python tableau/construir_tableau.py                                       # libro de Tableau
Rscript -e "rmarkdown::render('memoria/memoria.Rmd')"
Rscript -e "pagedown::chrome_print('memoria/memoria.html', 'memoria/memoria.pdf')"
```

`R/00_estilo.R` no se ejecuta por separado: guarda la paleta y el tema gráfico comunes, y lo cargan el script de figuras, el dashboard y la memoria.

Las cifras de los textos (dashboard y memoria) no están escritas a mano: se calculan al compilar a partir de `datos/procesados/`. Por eso los dos dashboards y la memoria siempre dicen lo mismo.
