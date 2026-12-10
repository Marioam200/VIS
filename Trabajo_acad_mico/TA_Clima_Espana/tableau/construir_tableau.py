# -*- coding: utf-8 -*-
"""
Genera el libro de Tableau del trabajo «¿Se está calentando España? 1961–2025».

Usa la librería cwtwb (https://github.com/aidatacooper/cwtwb), que escribe el XML de
Tableau (.twb), para que el libro sea reproducible a partir de los datos. El
resultado se abre y se puede seguir editando en Tableau Desktop con normalidad.

Entrada : tableau/clima_espana_tableau.csv   (lo crea R/04_datos_tableau.R)
Salida  : tableau/clima_espana.twb   (enlazado al CSV de esta carpeta)
          tableau/clima_espana.twbx  (empaquetado con los datos: el que se entrega)

Ejecutar desde la carpeta del proyecto:
    python tableau/construir_tableau.py
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

from cwtwb import TWBEditor
from cwtwb.charts.helpers import setup_mapsources
from lxml import etree as _et

RAIZ = Path(__file__).resolve().parent
CSV = RAIZ / "clima_espana_tableau.csv"
SALIDA = RAIZ / "clima_espana.twb"
PLANTILLA = Path(sys.modules["cwtwb"].__file__).parent / "references" / "empty_template.twb"

# --- Paleta (la misma que el dashboard de R) ---------------------------------
TEXTO, TEXTO2, GRIS = "#191919", "#5f5f5f", "#d0d0d0"
CALIDO, FRIO = "#b2182b", "#2166ac"
NOCHE, NOCHE_CLARA, DIA = "#6a51a3", "#bcbddc", "#d94801"
RDBU = ["#2166ac", "#67a9cf", "#d1e5f0", "#f7f7f7", "#fddbc7", "#ef8a62", "#b2182b"]

ESPANA = {"column": "Tipo", "values": ["España peninsular"]}
OBSERVATORIOS = {"column": "Tipo", "values": ["Observatorio"]}
ESTACIONES = {"column": "Tipo", "values": ["Estación del año"]}


# --- Campos del CSV: tipo y función de cada columna --------------------------
def campos() -> list[dict]:
    cab = CSV.read_text(encoding="utf-8").splitlines()[0].split(",")
    texto = {"Tipo", "Observatorio", "Provincia", "Comunidad", "Zona", "Entorno", "Ámbito",
             "Periodo", "Estación", "Tendencia significativa", "Fecha del récord"}
    out = []
    for c in cab:
        if c in texto:
            out.append({"name": c, "datatype": "string", "role": "dimension"})
        elif c == "Año":
            out.append({"name": c, "datatype": "integer", "role": "dimension", "field_type": "ordinal"})
        elif c == "Fecha":
            out.append({"name": c, "datatype": "date", "role": "dimension"})
        elif c == "Latitud":
            out.append({"name": c, "datatype": "real", "role": "measure",
                        "semantic_role": "[Geographical].[Latitude]"})
        elif c == "Longitud":
            out.append({"name": c, "datatype": "real", "role": "measure",
                        "semantic_role": "[Geographical].[Longitude]"})
        else:
            out.append({"name": c, "datatype": "real", "role": "measure"})
    return out


def coma(expr: str, dec: int) -> str:
    """Número ≥ 0 con coma decimal y siempre `dec` decimales, en una fórmula de
    Tableau. STR usa punto y quita los ceros finales (43,0 °C saldría «43 °C»
    y +0,40 °C, «+0,4 °C»), así que se escriben la parte entera y los decimales
    por separado."""
    f = 10 ** dec
    n = f"INT(ROUND({expr} * {f}))"
    return f'STR(INT({n} / {f})) + "," + RIGHT("{"0" * dec}" + STR({n} % {f}), {dec})'


def eje(campo: str, ambito: str, titulo: str) -> dict:
    """Título de un eje (cadena vacía = sin título)."""
    return {"field": campo, "attr": "title", "class": "0", "scope": ambito, "value": titulo}


def main() -> None:
    ed = TWBEditor(str(PLANTILLA))
    ed.set_csv_connection(str(CSV), delimiter=",", fields=campos())
    ed.clear_worksheets()  # quita la hoja vacía de la plantilla
    ed._datasource.set("caption", "Clima España 1961–2025")

    observatorios = sorted({fila.split(",")[1] for fila in CSV.read_text(encoding="utf-8").splitlines()[1:]}
                           - {"España peninsular"})

    # --- Parámetro y campos calculados --------------------------------------
    ed.add_parameter("Observatorio elegido", datatype="string", default_value="Valencia",
                     domain_type="list", allowed_values=observatorios)

    calc = [
        # Cifras clave (LOD FIXED: un único valor para todo el libro)
        ("Anomalía 1996–2025", '{FIXED : AVG(IF [Tipo] = "España peninsular" AND [Año] >= 1996 THEN [Anomalía] END)}', "real"),
        ("Tendencia España", '{FIXED : AVG(IF [Tipo] = "España peninsular" THEN [Tendencia °C por década] END)}', "real"),
        ("Observatorios que se calientan", '{FIXED : COUNTD(IF [Tipo] = "Observatorio" AND [Tendencia significativa] = "Sí" AND [Tendencia °C por década] > 0 THEN [Observatorio] END)}', "integer"),
        ("Total de observatorios", '{FIXED : COUNTD(IF [Tipo] = "Observatorio" THEN [Observatorio] END)}', "integer"),
        ("Noches España 1961–1990", '{FIXED : AVG(IF [Tipo] = "España peninsular" THEN [Noches tropicales 1961–1990] END)}', "real"),
        ("Noches España 1996–2025", '{FIXED : AVG(IF [Tipo] = "España peninsular" THEN [Noches tropicales 1996–2025] END)}', "real"),
        # Textos de las tarjetas (coma decimal y signo)
        ("Tarjeta calentamiento", '"+" + ' + coma("[Anomalía 1996–2025]", 1) + ' + " °C"', "string"),
        ("Tarjeta tendencia", '"+" + ' + coma("[Tendencia España]", 2) + ' + " °C"', "string"),
        ("Tarjeta observatorios", 'STR([Observatorios que se calientan]) + " de " + STR([Total de observatorios])', "string"),
        ("Tarjeta noches", 'STR(ROUND([Noches España 1961–1990])) + " → " + STR(ROUND([Noches España 1996–2025]))', "string"),
        # Selección del observatorio (parámetro)
        ("Selección", 'IF [Observatorio] = [Parameters].[Observatorio elegido] THEN "Observatorio elegido" ELSE "Resto de observatorios" END', "string"),
        # Copias de «Selección» para las series: Tableau guarda un único mapa de
        # colores por campo, y cada serie necesita su propio color
        ("Selección · anomalía", 'IF [Observatorio] = [Parameters].[Observatorio elegido] THEN "Observatorio elegido" ELSE "Resto de observatorios" END', "string"),
        ("Selección · noches", 'IF [Observatorio] = [Parameters].[Observatorio elegido] THEN "Observatorio elegido" ELSE "Resto de observatorios" END', "string"),
        ("Selección · días", 'IF [Observatorio] = [Parameters].[Observatorio elegido] THEN "Observatorio elegido" ELSE "Resto de observatorios" END', "string"),
        # Textos de la ficha del observatorio
        ("Ficha tendencia", 'IF [Tendencia °C por década] >= 0 THEN "+" ELSE "−" END + ' + coma("ABS([Tendencia °C por década])", 2) + ' + " °C por década"', "string"),
        ("Ficha calentamiento", 'IF [Calentamiento entre periodos] >= 0 THEN "+" ELSE "−" END + ' + coma("ABS([Calentamiento entre periodos])", 1) + ' + " °C"', "string"),
        ("Ficha noches", 'STR(ROUND([Noches tropicales 1961–1990])) + " → " + STR(ROUND([Noches tropicales 1996–2025]))', "string"),
        ("Ficha días de calor", 'STR(ROUND([Días ≥35 °C 1961–1990])) + " → " + STR(ROUND([Días ≥35 °C 1996–2025]))', "string"),
        ("Ficha récord", coma("[Récord de máxima]", 1) + ' + " °C el " + [Fecha del récord]', "string"),
        # Diferencia de noches tropicales entre periodos (para ordenar)
        ("Aumento de noches tropicales", "[Noches tropicales 1996–2025] - [Noches tropicales 1961–1990]", "real"),
    ]
    for nombre, formula, tipo in calc:
        ed.add_calculated_field(nombre, formula, datatype=tipo)

    # =========================================================================
    # HOJAS DEL PANEL 1 · ESPAÑA
    # =========================================================================
    tarjetas = [
        ("Cifra · Calentamiento", "Tarjeta calentamiento", "más cálida en 1996–2025 que en 1961–1990", CALIDO),
        ("Cifra · Tendencia", "Tarjeta tendencia", "por década desde 1961 (tendencia de Sen, p < 0,001)", CALIDO),
        ("Cifra · Observatorios", "Tarjeta observatorios", "observatorios se calientan de forma significativa", CALIDO),
        ("Cifra · Noches", "Tarjeta noches", "noches tropicales al año (≥ 20 °C), 1961–1990 → 1996–2025", NOCHE),
    ]
    for hoja, campo, pie, color in tarjetas:
        ed.add_worksheet(hoja)
        ed.configure_chart(hoja, mark_type="Text", label=f"ATTR({campo})",
                           label_runs=[
                               {"field": f"ATTR({campo})", "fontsize": 26, "bold": True, "fontcolor": color, "fontalignment": "0"},
                               {"text": "\n" + pie, "fontsize": 10, "fontcolor": TEXTO2, "fontalignment": "0"},
                           ])
        ed.configure_worksheet_style(hoja, hide_gridlines=True, hide_borders=True, disable_tooltip=True)

    # Franjas de calentamiento (warming stripes de Ed Hawkins)
    ed.add_worksheet("Franjas")
    ed.configure_chart("Franjas", mark_type="Square", columns=["Año"], color="AVG(Anomalía)",
                       tooltip=["AVG(Anomalía)"], filters=[ESPANA])
    ed.configure_worksheet_style(
        "Franjas", hide_gridlines=True, hide_borders=True, hide_zeroline=True, hide_axes=True,
        hide_col_field_labels=True, hide_row_label="Año",
        color_style={"field": "AVG(Anomalía)", "palette": "red_blue_diverging_10_0", "reverse": True,
                     "center": 0, "min": -2.3, "max": 2.3})

    # Franjas por estación del año («¿cuándo?»): una fila por estación,
    # ordenadas de la que más se calienta (verano) a la que menos (invierno)
    ed.add_worksheet("Franjas por estación")
    ed.configure_chart("Franjas por estación", mark_type="Square", columns=["Año"], rows=["Estación"],
                       color="AVG(Anomalía)", sort_descending="AVG(Tendencia °C por década)",
                       tooltip=["AVG(Anomalía)", "AVG(Tendencia °C por década)"], filters=[ESTACIONES])
    ed.configure_worksheet_style(
        "Franjas por estación", hide_gridlines=True, hide_borders=True, hide_zeroline=True,
        hide_col_field_labels=True, hide_row_field_labels=True, hide_row_label="Año",
        color_style={"field": "AVG(Anomalía)", "palette": "red_blue_diverging_10_0", "reverse": True,
                     "center": 0, "min": -2.3, "max": 2.3})

    # Anomalía anual en barras
    ed.add_worksheet("Anomalía anual")
    ed.configure_chart("Anomalía anual", mark_type="Bar", columns=["YEARTRUNC(Fecha)"], rows=["AVG(Anomalía)"],
                       color="AVG(Anomalía)", tooltip=["AVG(Anomalía)", "AVG(Estaciones con dato)"],
                       filters=[ESPANA])
    ed.configure_worksheet_style(
        "Anomalía anual", hide_borders=True,
        axis_style={"per_field": [eje("YEARTRUNC(Fecha)", "cols", ""),
                                  eje("AVG(Anomalía)", "rows", "°C respecto a 1961–1990")]},
        color_style={"field": "AVG(Anomalía)", "palette": "red_blue_diverging_10_0", "reverse": True,
                     "center": 0, "min": -2.3, "max": 2.3})

    # Mapa de tendencias por observatorio
    ed.add_worksheet("Mapa de tendencias")
    ed.configure_chart("Mapa de tendencias", mark_type="Circle", columns=["AVG(Longitud)"], rows=["AVG(Latitud)"],
                       color="AVG(Tendencia °C por década)", detail="Observatorio",
                       tooltip=["ATTR(Provincia)", "AVG(Tendencia °C por década)", "ATTR(Tendencia significativa)",
                                "AVG(Calentamiento entre periodos)"],
                       filters=[OBSERVATORIOS, {"column": "Ámbito", "values": ["Península", "Melilla"]}])
    ed.configure_worksheet_style(
        "Mapa de tendencias",
        color_style={"field": "AVG(Tendencia °C por década)", "palette": "red_blue_diverging_10_0", "reverse": True,
                     "center": 0, "min": -0.6, "max": 0.6})

    # Noches tropicales: antes y ahora (diagrama de puntos de Cleveland)
    ed.add_worksheet("Noches tropicales por observatorio")
    ed.configure_chart("Noches tropicales por observatorio", mark_type="Circle", rows=["Observatorio"],
                       columns=["AVG(Noches tropicales)"], color="Periodo",
                       sort_descending="AVG(Aumento de noches tropicales)",
                       tooltip=["AVG(Noches tropicales)"],
                       filters=[OBSERVATORIOS, {"column": "Periodo", "values": ["1961–1990", "1996–2025"]}],
                       color_map={"1961–1990": NOCHE_CLARA, "1996–2025": NOCHE})
    ed.configure_worksheet_style("Noches tropicales por observatorio", hide_borders=True, hide_row_field_labels=True,
                                 axis_style={"per_field": [eje("AVG(Noches tropicales)", "cols", "Noches tropicales al año")]})

    # =========================================================================
    # HOJAS DEL PANEL 2 · TU CIUDAD
    # =========================================================================
    ed.add_worksheet("Mapa para elegir")
    ed.configure_chart("Mapa para elegir", mark_type="Circle", columns=["AVG(Longitud)"], rows=["AVG(Latitud)"],
                       color="Selección", detail="Observatorio", tooltip=["ATTR(Provincia)"],
                       filters=[OBSERVATORIOS],
                       color_map={"Observatorio elegido": CALIDO, "Resto de observatorios": "#9a9a9a"})

    ed.add_worksheet("Ficha del observatorio")
    ed.configure_chart("Ficha del observatorio", mark_type="Text", label="ATTR(Observatorio)",
                       label_extra=["ATTR(Provincia)", "ATTR(Ficha tendencia)", "ATTR(Ficha calentamiento)",
                                    "ATTR(Ficha noches)", "ATTR(Ficha días de calor)", "ATTR(Ficha récord)"],
                       label_runs=[
                           {"field": "ATTR(Observatorio)", "fontsize": 18, "bold": True, "fontcolor": CALIDO, "fontalignment": "0"},
                           {"text": "  ·  ", "fontsize": 12, "fontcolor": TEXTO2, "fontalignment": "0"},
                           {"field": "ATTR(Provincia)", "fontsize": 12, "fontcolor": TEXTO2, "fontalignment": "0"},
                           {"text": "\nTendencia 1961–2025:  ", "fontsize": 10, "fontcolor": TEXTO2, "fontalignment": "0"},
                           {"field": "ATTR(Ficha tendencia)", "fontsize": 12, "bold": True, "fontcolor": TEXTO, "fontalignment": "0"},
                           {"text": "\n1996–2025 frente a 1961–1990:  ", "fontsize": 10, "fontcolor": TEXTO2, "fontalignment": "0"},
                           {"field": "ATTR(Ficha calentamiento)", "fontsize": 12, "bold": True, "fontcolor": TEXTO, "fontalignment": "0"},
                           {"text": "\nNoches tropicales al año:  ", "fontsize": 10, "fontcolor": TEXTO2, "fontalignment": "0"},
                           {"field": "ATTR(Ficha noches)", "fontsize": 12, "bold": True, "fontcolor": NOCHE, "fontalignment": "0"},
                           {"text": "\nDías ≥ 35 °C al año:  ", "fontsize": 10, "fontcolor": TEXTO2, "fontalignment": "0"},
                           {"field": "ATTR(Ficha días de calor)", "fontsize": 12, "bold": True, "fontcolor": DIA, "fontalignment": "0"},
                           {"text": "\nMáxima más alta registrada:  ", "fontsize": 10, "fontcolor": TEXTO2, "fontalignment": "0"},
                           {"field": "ATTR(Ficha récord)", "fontsize": 12, "bold": True, "fontcolor": TEXTO, "fontalignment": "0"},
                       ],
                       filters=[OBSERVATORIOS, {"column": "Selección", "values": ["Observatorio elegido"]}])
    ed.configure_worksheet_style("Ficha del observatorio", hide_gridlines=True, hide_borders=True, disable_tooltip=True)

    series = [
        ("Anomalía del observatorio", "AVG(Anomalía)", CALIDO, "°C", "Selección · anomalía"),
        ("Noches tropicales del observatorio", "AVG(Noches tropicales)", NOCHE, "noches", "Selección · noches"),
        ("Días de calor del observatorio", "AVG(Días ≥35 °C)", DIA, "días", "Selección · días"),
    ]
    for hoja, medida, color, unidad, campo_sel in series:
        ed.add_worksheet(hoja)
        ed.configure_chart(hoja, mark_type="Line", columns=["YEARTRUNC(Fecha)"], rows=[medida],
                           color=campo_sel, detail="Observatorio", tooltip=[medida],
                           filters=[OBSERVATORIOS],
                           color_map={"Observatorio elegido": color, "Resto de observatorios": "#dcdcdc"})
        ed.configure_worksheet_style(hoja, hide_borders=True,
                                     axis_style={"per_field": [eje("YEARTRUNC(Fecha)", "cols", ""),
                                                               eje(medida, "rows", unidad)]})

    # Mapas: capa base de Tableau con latitud/longitud propias
    for hoja in ("Mapa de tendencias", "Mapa para elegir"):
        view = ed._find_worksheet(hoja).find("table/view")
        setup_mapsources(ed, view)

    # --- Títulos y descripciones de las hojas -------------------------------
    # Títulos-mensaje con la subpregunta delante (la misma gramática que en R):
    # pregunta en negrita, mensaje y, debajo, un subtítulo gris con la medida

    def titulo(hoja: str, pregunta: str, mensaje: str, subtitulo: str = "") -> None:
        ed.set_worksheet_title(hoja, mensaje)
        ft = ed._find_worksheet(hoja).find("layout-options/title/formatted-text")
        for c in list(ft):
            ft.remove(c)
        partes = []
        if pregunta:
            # Una pregunta que termina en «\n» deja el mensaje en su propia línea
            sep = "" if pregunta.endswith("\n") else " "
            partes.append((pregunta + sep, {"bold": "true", "fontcolor": TEXTO, "fontsize": "13"}))
        partes.append((mensaje, {"bold": "true" if pregunta else "false", "fontcolor": TEXTO, "fontsize": "13"}))
        if subtitulo:
            partes.append(("\n" + subtitulo, {"fontcolor": TEXTO2, "fontsize": "9"}))
        for texto, atr in partes:
            _et.SubElement(ft, "run", **atr).text = texto

    titulo("Franjas", "", "Cada franja es un año: azul, más frío que la media 1961–1990; rojo, más cálido")
    titulo("Anomalía anual", "¿Cuánto?", "34 de los últimos 35 años, más cálidos que 1961–1990",
           "Anomalía de la temperatura media anual, España peninsular (°C respecto a 1961–1990)")
    titulo("Franjas por estación", "¿Cuándo?", "El verano es la estación que más se calienta",
           "Anomalía de cada estación del año, ordenadas por su tendencia: verano +0,44 °C por década … invierno +0,25")
    titulo("Mapa de tendencias", "¿Dónde?", "Todos se calientan… menos Tarifa",
           "Tendencia 1961–2025, °C por década (Península y Melilla)")
    titulo("Noches tropicales por observatorio", "¿Cómo se nota?\n", "Las noches tropicales se disparan",
           "Noches al año con mínima ≥ 20 °C: 1961–1990 (claro) y 1996–2025 (oscuro)")
    titulo("Mapa para elegir", "", "Pulsa un observatorio para elegirlo", "Rojo: el elegido. Gris: el resto.")
    titulo("Anomalía del observatorio", "", "Anomalía anual (°C respecto a 1961–1990)")
    titulo("Noches tropicales del observatorio", "", "Noches tropicales al año (mínima ≥ 20 °C)")
    titulo("Días de calor del observatorio", "", "Días de calor al año (máxima ≥ 35 °C)")
    descripciones = {
        "Franjas": "65 años en 65 franjas. Los cuatro más cálidos son los cuatro últimos (2022–2025).",
        "Anomalía anual": "Media de las anomalías de los observatorios peninsulares. 1972 fue el año más frío (−1,0 °C) y 2022 el más cálido (+2,2 °C).",
        "Franjas por estación": "Tendencia de Sen 1961–2025: verano +0,44 °C por década; primavera +0,37; otoño +0,28; invierno +0,25 (todas con p < 0,05).",
        "Mapa de tendencias": "Pendiente de Sen 1961–2025. Solo Tarifa, expuesta al Estrecho, no muestra un calentamiento significativo. Los 5 observatorios de Canarias están en el panel «Tu ciudad».",
        "Noches tropicales por observatorio": "Ordenado por el aumento entre los dos periodos de 30 años.",
    }
    for hoja, d in descripciones.items():
        ed.set_worksheet_caption(hoja, d)

    # =========================================================================
    # PANELES
    # =========================================================================
    panel1 = {
        "type": "container", "direction": "vertical", "children": [
            {"type": "container", "direction": "horizontal", "fixed_size": 64, "children": [
                {"type": "text", "weight": 4, "runs": [
                    {"text": "¿Se está calentando España? ", "bold": True, "font_size": "22", "font_color": TEXTO},
                    {"text": "Sí: +1,1 °C respecto a 1961–1990, en casi todo el territorio y sobre todo en verano.\n",
                     "font_size": "14", "font_color": TEXTO2},
                    {"text": "39 observatorios de AEMET (NOAA GHCN-Daily), 1961–2025. Anomalía respecto a la media 1961–1990 de cada observatorio.",
                     "font_size": "10", "font_color": TEXTO2}]},
                {"type": "navigation_button", "target_dashboard": "Tu ciudad", "caption": "Ver tu ciudad →",
                 "background_color": "#1d1f24", "font_color": "#ffffff", "fixed_size": 150},
            ]},
            {"type": "container", "direction": "horizontal", "fixed_size": 92, "children": [
                {"type": "worksheet", "name": h, "show_title": False} for h, *_ in tarjetas]},
            # Tableau solo respeta de verdad los tamaños fijos: en cada fila hay
            # una única zona flexible y el resto tiene ancho o alto fijo
            {"type": "container", "direction": "horizontal", "weight": 1, "children": [
                {"type": "container", "direction": "vertical", "weight": 1, "children": [
                    {"type": "worksheet", "name": "Franjas", "fixed_size": 100, "fit": "entire"},
                    {"type": "container", "direction": "horizontal", "weight": 1, "children": [
                        {"type": "container", "direction": "vertical", "weight": 1, "children": [
                            {"type": "worksheet", "name": "Anomalía anual", "weight": 1},
                            {"type": "worksheet", "name": "Franjas por estación", "fixed_size": 165, "fit": "entire"},
                        ]},
                        {"type": "worksheet", "name": "Mapa de tendencias", "fixed_size": 430},
                    ]},
                ]},
                {"type": "worksheet", "name": "Noches tropicales por observatorio", "fixed_size": 390, "fit": "height"},
            ]},
            {"type": "container", "direction": "horizontal", "fixed_size": 26, "children": [
                {"type": "text", "text": "Interacción: pulsa un observatorio en el mapa para resaltarlo en el diagrama de noches tropicales (y al revés).",
                 "font_size": "10", "font_color": TEXTO2}]},
        ]}

    panel2 = {
        "type": "container", "direction": "vertical", "children": [
            {"type": "container", "direction": "horizontal", "fixed_size": 64, "children": [
                {"type": "text", "weight": 4, "runs": [
                    {"text": "Tu ciudad: ", "bold": True, "font_size": "22", "font_color": TEXTO},
                    {"text": "¿cómo ha cambiado el clima donde vives?\n", "font_size": "14", "font_color": TEXTO2},
                    {"text": "Elige un observatorio en el mapa o en la lista. Su serie se dibuja en color; el resto, en gris, sirve de contexto.",
                     "font_size": "10", "font_color": TEXTO2}]},
                {"type": "paramctrl", "parameter": "Observatorio elegido", "mode": "compact", "fixed_size": 230},
                {"type": "navigation_button", "target_dashboard": "España", "caption": "← Volver a España",
                 "background_color": "#1d1f24", "font_color": "#ffffff", "fixed_size": 150},
            ]},
            {"type": "container", "direction": "horizontal", "weight": 1, "children": [
                {"type": "container", "direction": "vertical", "fixed_size": 520, "children": [
                    {"type": "worksheet", "name": "Ficha del observatorio", "show_title": False, "fixed_size": 190, "fit": "entire"},
                    {"type": "worksheet", "name": "Mapa para elegir", "weight": 1},
                ]},
                {"type": "container", "direction": "vertical", "weight": 1, "children": [
                    {"type": "worksheet", "name": "Anomalía del observatorio", "weight": 1, "fit": "entire"},
                    {"type": "worksheet", "name": "Noches tropicales del observatorio", "weight": 1, "fit": "entire"},
                    {"type": "worksheet", "name": "Días de calor del observatorio", "weight": 1, "fit": "entire"},
                ]},
            ]},
        ]}

    capas = RAIZ / "_capas"
    capas.mkdir(exist_ok=True)

    def panel(nombre: str, capa: dict, hojas: list[str]) -> None:
        archivo = capas / f"{nombre}.json"
        archivo.write_text(json.dumps(capa, ensure_ascii=False, indent=1), encoding="utf-8")
        ed.add_dashboard(nombre, width=1400, height=900, layout=str(archivo), worksheet_names=hojas)

    hojas1 = [h for h, *_ in tarjetas] + ["Franjas", "Anomalía anual", "Franjas por estación",
                                         "Mapa de tendencias", "Noches tropicales por observatorio"]
    hojas2 = ["Ficha del observatorio", "Mapa para elegir", "Anomalía del observatorio",
              "Noches tropicales del observatorio", "Días de calor del observatorio"]

    # Cada botón necesita que su panel de destino exista: primero «Tu ciudad» sin
    # botón de vuelta, después «España» y por último «Tu ciudad» completo.
    sin_boton = json.loads(json.dumps(panel2))
    sin_boton["children"][0]["children"] = [c for c in sin_boton["children"][0]["children"]
                                            if c["type"] != "navigation_button"]
    panel("Tu ciudad", sin_boton, hojas2)
    panel("España", panel1, hojas1)
    panel("Tu ciudad", panel2, hojas2)
    # Al rehacer «Tu ciudad» cambia su identificador: se actualiza el botón de «España»
    uuid = ed.root.find("./windows/window[@class='dashboard'][@name='Tu ciudad']/simple-id").get("uuid")
    for b in ed.root.findall("./dashboards/dashboard[@name='España']//button"):
        b.set("action", f'tabdoc:goto-sheet window-id="{uuid}"')

    # --- Acciones ----------------------------------------------------------
    ed.add_dashboard_action("España", "highlight", source_sheet="Mapa de tendencias",
                            target_sheet="Noches tropicales por observatorio", fields=["Observatorio"],
                            caption="Resaltar el observatorio del mapa")
    ed.add_dashboard_action("España", "highlight", source_sheet="Noches tropicales por observatorio",
                            target_sheet="Mapa de tendencias", fields=["Observatorio"],
                            caption="Resaltar el observatorio del diagrama")
    for origen in ("Mapa para elegir", "Anomalía del observatorio", "Noches tropicales del observatorio",
                   "Días de calor del observatorio"):
        ed.add_dashboard_action("Tu ciudad", "parameter", source_sheet=origen, source_field="Observatorio",
                                target_parameter="Observatorio elegido", aggregation="attr",
                                clear_behavior="keep-current", caption=f"Elegir observatorio ({origen})")

    # --- Ajustes finales del XML ------------------------------------------
    # Borde gris en los puntos de los mapas: Tarifa, con tendencia casi nula, es
    # casi blanca y sin borde se perdería sobre el mapa base
    for hoja in ("Mapa de tendencias", "Mapa para elegir"):
        for regla in ed._find_worksheet(hoja).iter("style-rule"):
            if regla.get("element") == "mark":
                for atr, val in (("has-stroke", "true"), ("stroke-color", "#6e6e6e")):
                    _et.SubElement(regla, "format", attr=atr, value=val)

    # Ejes de años con una marca cada 10 años (1970, 1980…), como en R; sin esto
    # Tableau elige marcas en 1967, 1977… (mismo XML que usa Tableau al fijar
    # las marcas de un eje de fechas en «Editar eje»)
    for hoja in ("Anomalía anual", "Anomalía del observatorio", "Noches tropicales del observatorio",
                 "Días de calor del observatorio"):
        for regla in ed._find_worksheet(hoja).iter("style-rule"):
            if regla.get("element") != "axis":
                continue
            ref = next((f.get("field") for f in regla.findall("format") if ":Fecha:qk]" in (f.get("field") or "")), None)
            if ref:
                _et.SubElement(regla, "encoding", {
                    "attr": "space", "class": "0", "field": ref, "field-type": "quantitative",
                    "major-origin": "#1970-01-01#", "major-spacing": "10.0", "major-units": "years",
                    "scope": "cols", "type": "space"})

    # Nombres de observatorio completos en el diagrama de noches («Tenerife Norte
    # (Los Rodeos)» se cortaba con el ancho automático de la cabecera)
    hoja_noches = ed._find_worksheet("Noches tropicales por observatorio")
    ref_obs = hoja_noches.find("table/rows").text.strip()
    estilo = hoja_noches.find("table/style")
    regla_cab = next((r for r in estilo.findall("style-rule") if r.get("element") == "header"), None)
    if regla_cab is None:
        regla_cab = _et.SubElement(estilo, "style-rule", element="header")
    _et.SubElement(regla_cab, "format", attr="width", field=ref_obs, value="176")

    # El libro se abre en el panel «España» (la respuesta), no en una hoja suelta
    for w in ed.root.findall("./windows/window[@class='dashboard']"):
        if w.get("name") == "España":
            w.set("maximized", "true")

    # Formato español (coma decimal) para lo que muestra Tableau; el CSV se lee
    # con punto decimal (configuración regional en_US de la conexión).
    ed.root.set("locale", "es_ES")
    for rel in ed.root.iter("relation"):
        cols = rel.find("columns")
        if cols is not None and cols.get("locale"):
            cols.set("locale", "en_US")
    regional = {"locale": '"en_US"', "collation": '"en_US"', "currency": '"$"'}
    for atr in ed.root.iter("attribute"):
        if atr.get("name") in regional:
            atr.text = regional[atr.get("name")]

    # Latitud y longitud con su función geográfica: así Tableau dibuja el mapa base
    ds = ed._datasource
    for campo, rol in (("Latitud", "[Geographical].[Latitude]"), ("Longitud", "[Geographical].[Longitude]")):
        col = ds.find(f"column[@name='[{campo}]']")
        if col is None:
            col = _et.Element("column", caption=campo, datatype="real", name=f"[{campo}]",
                                role="measure", type="quantitative")
            primera = ds.find("column")
            if primera is not None:
                primera.addprevious(col)
            else:
                ds.append(col)
        col.set("semantic-role", rol)

    # Recuentos (noches, días) sin decimales: así los ejes marcan 0, 50, 100…
    # y no 0,0, 50,0, 100,0; las medias de 30 años se leen redondeadas, como en
    # la ficha («57 → 86»)
    formatos = {
        "n#,##0.0;-#,##0.0": ["Anomalía", "Anomalía de las máximas", "Anomalía de las mínimas", "Media móvil 11 años",
                              "Temperatura media", "Máxima media", "Mínima media", "Media 1961–1990",
                              "Calentamiento entre periodos", "Récord de máxima", "Anomalía 1996–2025"],
        "n#,##0.00;-#,##0.00": ["Tendencia °C por década", "Tendencia noches tropicales por década", "Tendencia España"],
        "n#,##0;-#,##0": ["Estaciones con dato", "Altitud", "Noches tropicales 1961–1990", "Noches tropicales 1996–2025",
                          "Días ≥35 °C 1961–1990", "Días ≥35 °C 1996–2025", "Noches tropicales", "Noches tórridas",
                          "Días ≥35 °C", "Días ≥40 °C", "Días de helada", "Aumento de noches tropicales"],
    }
    for fmt, lista in formatos.items():
        for campo in lista:
            ed.set_field_format(campo, fmt)
    for dep in ed.root.iter("datasource-dependencies"):
        for campo, rol in (("Latitud", "[Geographical].[Latitude]"), ("Longitud", "[Geographical].[Longitude]")):
            for col in dep.findall(f"column[@name='[{campo}]']"):
                col.set("semantic-role", rol)

    print(ed.validate_schema())
    ed.save(str(SALIDA))
    print("Guardado:", SALIDA)
    # Libro empaquetado (.twbx): incluye el CSV y se abre en cualquier ordenador
    empaquetado = SALIDA.with_suffix(".twbx")
    TWBEditor.open_existing(str(SALIDA)).save(str(empaquetado))
    print("Guardado:", empaquetado)


if __name__ == "__main__":
    main()
