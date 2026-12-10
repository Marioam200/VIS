# Dashboard en Tableau · «¿Se está calentando España? 1961–2025»

Contenido de esta carpeta:

| Archivo | Qué es |
|---|---|
| `clima_espana.twbx` | **Libro empaquetado (el que se entrega)**. Incluye los datos; se abre en cualquier ordenador con Tableau Desktop 2026.1 o posterior. |
| `clima_espana.twb` | El mismo libro sin empaquetar, enlazado a `clima_espana_tableau.csv` de esta carpeta. |
| `clima_espana_tableau.csv` | Datos en una sola tabla larga (2.693 filas), con la columna `Tipo` para distinguir tres clases de fila: `Observatorio` (una por observatorio y año: 2.369), `España peninsular` (el agregado anual: 65) y `Estación del año` (la anomalía peninsular de cada estación y año: 259). Lo genera `R/04_datos_tableau.R`. |
| `construir_tableau.py` | Script que genera el libro con la librería [cwtwb](https://github.com/aidatacooper/cwtwb). Así el libro se puede reproducir desde los datos. |
| `_capas/` | Disposición de los dos paneles en JSON (la usa el script). |

> Nota: Tableau Desktop necesita una licencia activada (la de estudiante que da la asignatura, o la edición gratuita, «Usar Tableau gratis», en la primera pantalla). Sin licencia el libro no se abre.

---

## 1. Qué contiene el libro

El libro se abre directamente en el panel «España». Los dos paneles se comprobaron en Tableau Desktop 2026.2 (capturas en `memoria/figuras/capturas/tableau_1.png` y `tableau_2.png`).

### Panel «España» (1400 × 900)

| Zona | Hoja | Codificación | Para qué |
|---|---|---|---|
| Cabecera | (texto) + botón «Ver tu ciudad →» | — | Pregunta y respuesta en una frase. |
| Cifras clave | `Cifra · Calentamiento`, `Cifra · Tendencia`, `Cifra · Observatorios`, `Cifra · Noches` | Texto (BAN) con campos LOD `{FIXED}` | +1,1 °C · +0,34 °C/década · 38 de 39 · 15 → 28 noches. |
| Franjas | `Franjas` | Cuadrado; columnas = Año (discreto); color = AVG(Anomalía), divergente rojo-azul centrado en 0 | Las *warming stripes* de Ed Hawkins como gancho visual. |
| Barras | `Anomalía anual` | Barras; columnas = año continuo (una marca cada 10 años); filas = AVG(Anomalía); mismo color | El detalle año a año y los valores. |
| Franjas por estación | `Franjas por estación` | Cuadrado; columnas = Año; filas = Estación, ordenadas por su tendencia (verano arriba, invierno abajo); mismo color | ¿Cuándo se nota más? El verano es la fila más roja. |
| Mapa | `Mapa de tendencias` | Círculos con borde gris sobre mapa base; Latitud/Longitud con función geográfica; color = tendencia (°C/década); solo Península y Melilla (con Canarias el encuadre dejaba la Península diminuta) | ¿Es igual en todo el territorio? El borde hace visible Tarifa, casi blanca. |
| Puntos | `Noches tropicales por observatorio` | Diagrama de puntos de Cleveland: filas = observatorio (ordenado por aumento), columnas = noches, color = periodo | ¿Cómo se nota en el día a día? |

Los títulos siguen la gramática del dashboard de R: la subpregunta en negrita delante del mensaje (*¿Cuánto? 34 de los últimos 35 años, más cálidos que 1961–1990*; *¿Dónde? Todos se calientan… menos Tarifa*; *¿Cuándo? El verano es la estación que más se calienta*; *¿Cómo se nota? Las noches tropicales se disparan*) y debajo, en gris, qué se mide.

**Acciones**: resaltado (*highlight*) en las dos direcciones entre el mapa y el diagrama de puntos, por `Observatorio`.

### Panel «Tu ciudad» (1400 × 900)

| Zona | Hoja | Codificación |
|---|---|---|
| Cabecera | texto + control del parámetro `Observatorio elegido` + botón «← Volver a España» | — |
| Ficha | `Ficha del observatorio` | Texto enriquecido con campos calculados (tendencia, cambio entre periodos, noches, días de calor, récord). Filtro: `Selección = Observatorio elegido`. |
| Mapa | `Mapa para elegir` | Círculos; color = `Selección` (rojo el elegido, gris el resto). |
| Series | `Anomalía del observatorio`, `Noches tropicales del observatorio`, `Días de calor del observatorio` | Líneas por observatorio; color = `Selección · anomalía`, `Selección · noches` y `Selección · días` (el elegido en rojo, morado o naranja; los demás en gris claro como contexto). |

**Acciones**: acción de **parámetro** desde el mapa y desde las tres series: al pulsar un observatorio (o una línea gris) se convierte en el elegido. El valor inicial es Valencia.

---

## 2. Construirlo a mano en Tableau Desktop (paso a paso)

Sirve para comprobar el libro generado, para modificarlo o para grabar el vídeo construyéndolo.

### 2.1 Datos
1. *Conectar → Archivo de texto* → `clima_espana_tableau.csv`.
2. En la pestaña de datos, comprobar los tipos:
   - `Año` → Número entero y **Dimensión** (arrastrar a Dimensiones).
   - `Fecha` → Fecha.
   - `Latitud` y `Longitud` → *Función geográfica → Latitud / Longitud*.
3. Configuración regional del libro: *Archivo → Configuración regional → Español (España)* (coma decimal).

### 2.2 Parámetro y campos calculados
- Parámetro **Observatorio elegido**: cadena, *Lista* (añadir desde el campo `Observatorio`), valor actual «Valencia».
- Campos calculados (*Análisis → Crear campo calculado*):

```text
Anomalía 1996–2025   = {FIXED : AVG(IF [Tipo] = "España peninsular" AND [Año] >= 1996 THEN [Anomalía] END)}
Tendencia España     = {FIXED : AVG(IF [Tipo] = "España peninsular" THEN [Tendencia °C por década] END)}
Observatorios que se calientan =
   {FIXED : COUNTD(IF [Tipo] = "Observatorio" AND [Tendencia significativa] = "Sí"
                      AND [Tendencia °C por década] > 0 THEN [Observatorio] END)}
Total de observatorios = {FIXED : COUNTD(IF [Tipo] = "Observatorio" THEN [Observatorio] END)}
Noches España 1961–1990 = {FIXED : AVG(IF [Tipo] = "España peninsular" THEN [Noches tropicales 1961–1990] END)}
Noches España 1996–2025 = {FIXED : AVG(IF [Tipo] = "España peninsular" THEN [Noches tropicales 1996–2025] END)}

Tarjeta calentamiento = "+" + STR(INT(INT(ROUND([Anomalía 1996–2025] * 10)) / 10)) + ","
                        + RIGHT("0" + STR(INT(ROUND([Anomalía 1996–2025] * 10)) % 10), 1) + " °C"
Tarjeta tendencia     = "+" + STR(INT(INT(ROUND([Tendencia España] * 100)) / 100)) + ","
                        + RIGHT("00" + STR(INT(ROUND([Tendencia España] * 100)) % 100), 2) + " °C"
Tarjeta observatorios = STR([Observatorios que se calientan]) + " de " + STR([Total de observatorios])
Tarjeta noches        = STR(ROUND([Noches España 1961–1990])) + " → " + STR(ROUND([Noches España 1996–2025]))

Selección = IF [Observatorio] = [Observatorio elegido] THEN "Observatorio elegido"
            ELSE "Resto de observatorios" END
Selección · anomalía, Selección · noches, Selección · días = la misma fórmula
Aumento de noches tropicales = [Noches tropicales 1996–2025] - [Noches tropicales 1961–1990]
```

Los campos `Ficha …` del libro son textos con el mismo patrón, para mostrar la coma decimal y el signo. El patrón escribe por separado la parte entera y los decimales porque `STR` usa punto y quita los ceros finales: con `REPLACE(STR(ROUND(x, 2)), ".", ",")` Madrid saldría «+0,4 °C por década» en vez de «+0,40» y Cádiz, «43 °C» en vez de «43,0 °C». A mano es más cómodo poner la medida en *Texto* y darle un formato de número con los decimales fijos, el signo y la unidad (*Formato → Números → Personalizado*).

Las tres copias de `Selección` son necesarias porque Tableau guarda **un único mapa de colores por campo**: si las tres series usaran `Selección`, el elegido saldría del mismo color en las tres.

Formatos de número (*Propiedades predeterminadas → Formato de número*): anomalías con 1 decimal, tendencias con 2 y recuentos (noches, días) **sin decimales**, para que los ejes marquen 0, 50, 100 y no 0,0, 50,0, 100,0.

### 2.3 Hojas
| Hoja | Pasos |
|---|---|
| Cifras (×4) | Arrastrar `Tarjeta …` a *Texto*. Editar el texto: valor en 26 pt negrita (rojo `#b2182b`, o morado `#6a51a3` para las noches) y debajo una línea explicativa en 10 pt gris. |
| Franjas | Filtro `Tipo = España peninsular`. `Año` a Columnas, marca *Cuadrado*, `AVG(Anomalía)` a Color → *Editar colores*: Rojo-azul divergente, **invertido**, centro 0, rango −2,3 a +2,3. Ocultar la cabecera (clic derecho en `Año` → desmarcar *Mostrar encabezado*). Ajuste: *Vista completa*. |
| Anomalía anual | Filtro `Tipo = España peninsular`. `YEAR(Fecha)` continuo a Columnas, `AVG(Anomalía)` a Filas, marca *Barra*, mismo color que las franjas. *Editar eje* de los años → *Marcas de graduación: fijas*, cada 10 años desde el 1/1/1970 (si no, Tableau marca 1967, 1977…). |
| Franjas por estación | Filtro `Tipo = Estación del año`. `Año` a Columnas y `Estación` a Filas (ordenar por `AVG(Tendencia °C por década)`, descendente), marca *Cuadrado*, `AVG(Anomalía)` a Color con la misma escala que las franjas. Ocultar la cabecera de `Año`. Ajuste: *Vista completa*. |
| Mapa de tendencias | Filtros `Tipo = Observatorio` y `Ámbito ∈ {Península, Melilla}`. Doble clic en `Longitud` y `Latitud`, `Observatorio` a Detalle, `AVG(Tendencia °C por década)` a Color (rojo-azul invertido, centro 0, ±0,6; *Efectos → Borde* gris `#6e6e6e`), marca *Círculo*. Descripción emergente: provincia, tendencia, significación y calentamiento entre periodos. |
| Noches tropicales por observatorio | Filtros `Tipo = Observatorio` y `Periodo ∈ {1961–1990, 1996–2025}`. `Observatorio` a Filas (ordenar por `Aumento de noches tropicales`, descendente), `AVG(Noches tropicales)` a Columnas, `Periodo` a Color (claro `#bcbddc`, oscuro `#6a51a3`), marca *Círculo*. Ajuste: *Ajustar altura*. Ensanchar la cabecera de filas (unos 176 px) para que quepa «Tenerife Norte (Los Rodeos)». |
| Mapa para elegir | Como el mapa de tendencias, pero con todos los observatorios (también Canarias, para poder elegirlos) y `Selección` a Color (rojo `#b2182b` / gris `#9a9a9a`). |
| Ficha del observatorio | Filtros `Tipo = Observatorio` y `Selección = Observatorio elegido`; los campos `Ficha …`, `Observatorio` y `Provincia` a Texto y componer el texto. |
| Series (×3) | Filtro `Tipo = Observatorio`. `YEAR(Fecha)` continuo a Columnas (marcas fijas cada 10 años, como en las barras); `AVG(Anomalía)` / `AVG(Noches tropicales)` / `AVG(Días ≥35 °C)` a Filas; `Observatorio` a Detalle; `Selección · anomalía` / `Selección · noches` / `Selección · días` a Color (rojo `#b2182b`, morado `#6a51a3` o naranja `#d94801` para el elegido, `#dcdcdc` para el resto). En la leyenda de color, «Observatorio elegido» arriba (así se dibuja delante). Ajuste: *Vista completa*. |

### 2.4 Paneles y acciones
> En los contenedores en mosaico, Tableau **no respeta proporciones**: solo tamaños fijos. Por eso cada fila o columna tiene un tamaño fijo salvo una, que ocupa el resto.

1. Panel «España» de 1400 × 900: contenedor vertical con cabecera (texto + botón de navegación; alto fijo de 64 px), fila de 4 cifras (92 px), cuerpo y pie con la instrucción de interacción (26 px). El cuerpo es una fila con dos columnas:
   - a la izquierda, las franjas (alto fijo de 100 px) y, debajo, las barras con las franjas por estación (alto fijo de 165 px) junto al mapa (ancho fijo de 430 px);
   - a la derecha, ocupando toda la altura, el diagrama de puntos (ancho fijo de 390 px), para que los 39 nombres se lean.
2. Panel «Tu ciudad»: cabecera con el control del parámetro y botón de vuelta; a la izquierda una columna de 520 px con la ficha (alto fijo de 190 px) y el mapa; a la derecha las tres series, una debajo de otra.
3. *Panel → Acciones*:
   - «España»: *Resaltar* del mapa al diagrama de puntos, y al revés, campo `Observatorio`, al seleccionar.
   - «Tu ciudad»: *Cambiar valor de parámetro* desde `Mapa para elegir` y las tres series; campo de origen `Observatorio`; parámetro `Observatorio elegido`; al borrar la selección, mantener el valor.

---

## 3. Regenerar el libro desde los datos

```bash
Rscript R/04_datos_tableau.R          # crea tableau/clima_espana_tableau.csv
pip install cwtwb                     # una vez
python tableau/construir_tableau.py   # crea clima_espana.twb y clima_espana.twbx
```

El script deja el libro listo para entregar: se abre en el panel «España» y ya se revisó en Tableau Desktop 2026.2. Si se cambia algo del script, conviene volver a abrirlo y mirar los dos paneles antes de entregar.

> El script imprime el resultado de validar el XML con el esquema oficial de Tableau 2026.1. Avisa de que el elemento que sigue a `<worksheets>` «no se esperaba»: el aviso aparece igual con la plantilla vacía de cwtwb (de la versión 2025.3), así que viene de la diferencia de versiones de la plantilla y no de este libro.
