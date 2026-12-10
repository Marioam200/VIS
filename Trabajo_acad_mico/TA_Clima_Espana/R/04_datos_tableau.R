# =============================================================================
# FASE 2 (bis) · FORMATEADO PARA TABLEAU
# Trabajo académico de Visualización · "¿Se está calentando España?"
# -----------------------------------------------------------------------------
# Tableau trabaja mejor con UNA tabla larga y ordenada (tidy) que con varias
# tablas unidas. Este script reúne los resultados del minado en un único CSV:
#
#   · una fila por observatorio y año (39 × 65), con los indicadores anuales
#     (temperatura, anomalía, noches tropicales, días de calor...);
#   · los indicadores fijos de cada observatorio (tendencia, medias de los
#     dos periodos de 30 años, récord) repetidos en cada fila, para usarlos en
#     el mapa y en los ránkings sin necesidad de uniones;
#   · 65 filas más con el agregado "España peninsular" (Tipo = España
#     peninsular), para que las cifras clave de Tableau coincidan exactamente
#     con las del dashboard de R;
#   · 259 filas con la anomalía peninsular de cada estación del año
#     (Tipo = Estación del año; 65 por estación, 64 en invierno porque el
#     invierno de 1961 empieza en diciembre de 1960), con la tendencia de Sen
#     de cada estación, para las franjas estacionales («¿cuándo?»).
#
# Los nombres de columna van en español y sin puntos ni paréntesis (Tableau los
# usa en sus expresiones). Separador decimal: punto; codificación UTF-8.
#
# Ejecutar desde la carpeta del proyecto:  Rscript R/04_datos_tableau.R
# =============================================================================

suppressPackageStartupMessages({
  library(data.table)
  library(trend)      # mk.test: prueba de Mann-Kendall
})

dir_proc <- file.path("datos", "procesados")
dir_tab  <- "tableau"
dir.create(dir_tab, showWarnings = FALSE)

res   <- fread(file.path(dir_proc, "resumen_estacion.csv"), encoding = "UTF-8")[incluida == TRUE]
anual <- fread(file.path(dir_proc, "anual_estacion.csv"), encoding = "UTF-8")
agr   <- fread(file.path(dir_proc, "serie_agregada.csv"), encoding = "UTF-8")[ambito == "Península"]
tend  <- fread(file.path(dir_proc, "tendencias_agregado.csv"), encoding = "UTF-8")[ambito == "Península"]
estac <- fread(file.path(dir_proc, "estacional_agregada.csv"), encoding = "UTF-8")[ambito == "Península"]

periodo <- function(a) fifelse(a <= 1990, "1961–1990", fifelse(a >= 1996, "1996–2025", "1991–1995"))
fecha_es <- function(f) format(as.IDate(f), "%d/%m/%Y")

# --- Filas de observatorio ---------------------------------------------------
fijos <- res[, .(
  id,
  Observatorio = nombre, Provincia = provincia, Comunidad = comunidad, Zona = zona,
  Entorno = entorno, `Ámbito` = ambito,
  Latitud = lat, Longitud = lon, Altitud = altitud,
  `Tendencia °C por década` = sen_decada_tmed,
  `Tendencia significativa` = fifelse(p_mk_tmed < 0.05, "Sí", "No"),
  `Tendencia noches tropicales por década` = sen_decada_noches_trop,
  `Media 1961–1990` = media_1961_1990_tmed,
  `Calentamiento entre periodos` = diferencia_tmed,
  `Noches tropicales 1961–1990` = media_1961_1990_noches_trop,
  `Noches tropicales 1996–2025` = media_1996_2025_noches_trop,
  `Días ≥35 °C 1961–1990` = media_1961_1990_dias_35,
  `Días ≥35 °C 1996–2025` = media_1996_2025_dias_35,
  `Récord de máxima` = tmax_record,
  `Fecha del récord` = fecha_es(fecha_tmax_record)
)]

obs <- merge(anual[id %in% fijos$id], fijos, by = "id")
obs <- obs[, .(
  Tipo = "Observatorio",
  Observatorio, Provincia, Comunidad, Zona, Entorno, `Ámbito`, Latitud, Longitud, Altitud,
  `Año` = anio, Fecha = sprintf("%d-01-01", anio), Periodo = periodo(anio),
  `Temperatura media` = tmed, `Máxima media` = tmax, `Mínima media` = tmin,
  `Anomalía` = anom_tmed, `Anomalía de las máximas` = anom_tmax, `Anomalía de las mínimas` = anom_tmin,
  `Media móvil 11 años` = NA_real_,
  `Noches tropicales` = noches_trop, `Noches tórridas` = noches_torr,
  `Días ≥35 °C` = dias_35, `Días ≥40 °C` = dias_40, `Días de helada` = dias_helada,
  `Estaciones con dato` = NA_integer_,
  `Tendencia °C por década`, `Tendencia significativa`, `Tendencia noches tropicales por década`,
  `Media 1961–1990`, `Calentamiento entre periodos`,
  `Noches tropicales 1961–1990`, `Noches tropicales 1996–2025`,
  `Días ≥35 °C 1961–1990`, `Días ≥35 °C 1996–2025`,
  `Récord de máxima`, `Fecha del récord`
)]

# --- Filas del agregado peninsular ------------------------------------------
t_par <- function(v) tend[variable == v, sen_decada]
p_par <- function(v) tend[variable == v, p_mk]
ref_rec <- function(v, a) agr[anio %in% a, mean(get(v), na.rm = TRUE)]
pen <- agr[, .(
  Tipo = "España peninsular",
  Observatorio = "España peninsular", Provincia = NA_character_, Comunidad = NA_character_,
  Zona = NA_character_, Entorno = NA_character_, `Ámbito` = "Península",
  Latitud = NA_real_, Longitud = NA_real_, Altitud = NA_real_,
  `Año` = anio, Fecha = sprintf("%d-01-01", anio), Periodo = periodo(anio),
  `Temperatura media` = tmed, `Máxima media` = tmax, `Mínima media` = tmin,
  `Anomalía` = anom_tmed, `Anomalía de las máximas` = anom_tmax, `Anomalía de las mínimas` = anom_tmin,
  `Media móvil 11 años` = anom_tmed_mm11,
  `Noches tropicales` = noches_trop, `Noches tórridas` = noches_torr,
  `Días ≥35 °C` = dias_35, `Días ≥40 °C` = dias_40, `Días de helada` = dias_helada,
  `Estaciones con dato` = n_estaciones,
  `Tendencia °C por década` = t_par("tmed"),
  `Tendencia significativa` = fifelse(p_par("tmed") < 0.05, "Sí", "No"),
  `Tendencia noches tropicales por década` = t_par("noches_trop"),
  `Media 1961–1990` = ref_rec("tmed", 1961:1990),
  `Calentamiento entre periodos` = ref_rec("anom_tmed", 1996:2025) - ref_rec("anom_tmed", 1961:1990),
  `Noches tropicales 1961–1990` = ref_rec("noches_trop", 1961:1990),
  `Noches tropicales 1996–2025` = ref_rec("noches_trop", 1996:2025),
  `Días ≥35 °C 1961–1990` = ref_rec("dias_35", 1961:1990),
  `Días ≥35 °C 1996–2025` = ref_rec("dias_35", 1996:2025),
  `Récord de máxima` = NA_real_, `Fecha del récord` = NA_character_
)]

# --- Filas de las estaciones del año (agregado peninsular) -------------------
# Misma pendiente de Sen que en R/03_minado.R: mediana de las pendientes entre
# todos los pares de años con dato.
sen_decada <- function(a, y) { d <- outer(y, y, "-") / outer(a, a, "-"); 10 * median(d[upper.tri(d)]) }
est <- estac[!is.na(anom_tmed)][, `:=`(sen = sen_decada(anio, anom_tmed),
                                       p = mk.test(anom_tmed)$p.value), by = estacion]
est <- est[, .(
  Tipo = "Estación del año",
  Observatorio = "España peninsular", `Ámbito` = "Península",
  `Estación` = estacion,
  `Año` = anio, Fecha = sprintf("%d-01-01", anio), Periodo = periodo(anio),
  `Anomalía` = anom_tmed,
  `Tendencia °C por década` = sen,
  `Tendencia significativa` = fifelse(p < 0.05, "Sí", "No")
)]

tab <- rbind(obs, pen, est, fill = TRUE)
setcolorder(tab, "Estación", after = "Periodo")
setorder(tab, Tipo, Observatorio, `Estación`, `Año`, na.last = FALSE)
num_cols <- names(tab)[vapply(tab, is.double, logical(1))]
tab[, (num_cols) := lapply(.SD, round, 4), .SDcols = num_cols]

archivo <- file.path(dir_tab, "clima_espana_tableau.csv")
fwrite(tab, archivo, na = "", bom = FALSE)

# --- Comprobaciones (deben coincidir con el dashboard de R) ------------------
cat("Filas:", nrow(tab), "· observatorios:", uniqueN(obs$Observatorio), "· años:", uniqueN(tab$`Año`), "\n")
print(est[, .(filas = .N, tendencia = round(`Tendencia °C por década`[1], 2),
              significativa = `Tendencia significativa`[1]), by = `Estación`])
cat("Anomalía peninsular 1996–2025:", round(pen[`Año` >= 1996, mean(`Anomalía`)], 2), "°C\n")
cat("Tendencia peninsular:", round(t_par("tmed"), 3), "°C/década\n")
cat("Noches tropicales (media peninsular): ", round(pen$`Noches tropicales 1961–1990`[1], 1), "→",
    round(pen$`Noches tropicales 1996–2025`[1], 1), "\n")
cat("Escrito:", archivo, "\n")
