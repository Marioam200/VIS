# =============================================================================
# FASE 4 · MINADO
# Trabajo académico de Visualización · "¿Se está calentando España?"
# -----------------------------------------------------------------------------
# Pregunta: ¿Cuánto se ha calentado España desde 1961, es igual en todo el
# territorio y cómo se nota en el día a día (noches y días de calor extremo)?
#
# Indicadores (definiciones de AEMET / índices ETCCDI de la OMM):
#   · tmed              temperatura media diaria = (tmax + tmin) / 2
#   · anomalía          diferencia respecto a la media 1961-1990 de la propia
#                       estación (periodo de referencia clásico de la OMM)
#   · noche tropical    tmin >= 20 °C        · noche tórrida   tmin >= 25 °C
#   · día de calor      tmax >= 35 °C        · día extremo     tmax >= 40 °C
#   · día de helada     tmin <  0 °C
# Tendencia: pendiente de Sen (robusta a valores atípicos) y test de
#   Mann-Kendall (significación), ambos en el paquete 'trend'. También se
#   guarda la pendiente por mínimos cuadrados (MCO) para comparar.
# Agregado "España peninsular": media de las anomalías de las estaciones de
#   la Península (como AEMET, sin Canarias ni Melilla). Promediar anomalías y
#   no temperaturas evita que el resultado dependa de qué estaciones tienen
#   dato cada año (no es lo mismo que falte Soria que Sevilla).
#
# Ejecutar desde la carpeta del proyecto:  Rscript R/03_minado.R
# =============================================================================

suppressPackageStartupMessages({
  library(data.table)
  library(trend)
})

dir_proc <- file.path("datos", "procesados")
est    <- fread(file.path(dir_proc, "estaciones.csv"))[incluida == TRUE]
diario <- fread(file.path(dir_proc, "clima_diario.csv.gz"))
diario[, fecha := as.IDate(fecha)]
diario[, tmed := (tmax + tmin) / 2]

REF   <- 1961:1990          # periodo de referencia OMM
RECIE <- 1996:2025          # últimos 30 años (mismo tamaño que la referencia)

# --- 1. Indicadores mensuales -------------------------------------------------
# Los recuentos se escalan por los días con dato del mes para no infravalorar
# los meses con huecos (como máximo 11 días ausentes en un mes válido).
dm <- c(31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31)
diario[, dias_mes := dm[mes] + as.integer(mes == 2 & ((anio %% 4 == 0 & anio %% 100 != 0) | anio %% 400 == 0))]
mensual <- diario[!is.na(tmax) & !is.na(tmin), .(
  dias          = .N,
  dias_mes      = first(dias_mes),
  tmed          = mean(tmed),
  tmax          = mean(tmax),
  tmin          = mean(tmin),
  noches_trop   = sum(tmin >= 20),
  noches_torr   = sum(tmin >= 25),
  dias_35       = sum(tmax >= 35),
  dias_40       = sum(tmax >= 40),
  dias_helada   = sum(tmin < 0),
  anio_valido   = first(anio_valido)
), by = .(id, anio, mes)]
mensual[, factor := dias_mes / dias]
cnt <- c("noches_trop", "noches_torr", "dias_35", "dias_40", "dias_helada")
mensual[, (cnt) := lapply(.SD, function(v) v * factor), .SDcols = cnt]
mensual[, mes_valido := dias >= 20]

prcp_anual <- diario[, .(prcp = if (sum(!is.na(prcp)) >= 330) sum(prcp, na.rm = TRUE) * 365.25 / sum(!is.na(prcp)) else NA_real_),
                     by = .(id, anio)]

# Climatología mensual 1961-1990 y anomalías mensuales
clim_mes <- mensual[mes_valido & anio %in% REF, .(tmed_ref = mean(tmed), tmax_ref = mean(tmax),
                                                  tmin_ref = mean(tmin)), by = .(id, mes)]
mensual <- merge(mensual, clim_mes, by = c("id", "mes"))
mensual[, `:=`(anom_tmed = tmed - tmed_ref, anom_tmax = tmax - tmax_ref, anom_tmin = tmin - tmin_ref)]

# --- 2. Indicadores anuales (solo años válidos) ----------------------------
anual <- mensual[anio_valido == TRUE, .(
  tmed        = mean(tmed),            # media de las 12 medias mensuales
  tmax        = mean(tmax),
  tmin        = mean(tmin),
  noches_trop = sum(noches_trop),
  noches_torr = sum(noches_torr),
  dias_35     = sum(dias_35),
  dias_40     = sum(dias_40),
  dias_helada = sum(dias_helada)
), by = .(id, anio)]
anual <- merge(anual, prcp_anual, by = c("id", "anio"), all.x = TRUE)

vars <- c("tmed", "tmax", "tmin", "noches_trop", "noches_torr", "dias_35", "dias_40", "dias_helada")
ref_est <- anual[anio %in% REF, lapply(.SD, mean), by = id, .SDcols = vars]
setnames(ref_est, vars, paste0(vars, "_ref"))
anual <- merge(anual, ref_est, by = "id")
for (v in vars) anual[, (paste0("anom_", v)) := get(v) - get(paste0(v, "_ref"))]
anual[, (paste0(vars, "_ref")) := NULL]
anual <- merge(anual, est[, .(id, nombre, ambito, zona, entorno)], by = "id")
setorder(anual, nombre, anio)

# --- 3. Serie agregada por ámbito (España peninsular / Canarias) -------------
# indicador agregado = climatología media 1961-1990 de las estaciones del ámbito
#                      + media de las anomalías de las estaciones con dato ese año
clim_ambito <- merge(ref_est, est[, .(id, ambito)], by = "id")[
  , lapply(.SD, mean), by = ambito, .SDcols = paste0(vars, "_ref")]
agregado <- anual[ambito %in% c("Península", "Canarias"),
                  c(list(n_estaciones = .N), lapply(.SD, mean)),
                  by = .(ambito, anio), .SDcols = paste0("anom_", vars)]
agregado <- merge(agregado, clim_ambito, by = "ambito")
for (v in vars) agregado[, (v) := get(paste0(v, "_ref")) + get(paste0("anom_", v))]
agregado[, (paste0(vars, "_ref")) := NULL]
agregado[, rango_calido := frank(-anom_tmed, ties.method = "min"), by = ambito]
setorder(agregado, ambito, anio)

# Media móvil centrada de 11 años (suaviza la variabilidad interanual)
agregado[, anom_tmed_mm11 := frollmean(anom_tmed, 11, align = "center"), by = ambito]

# --- 4. Anomalías mensuales agregadas (mapa de calor año x mes) --------------
mensual <- merge(mensual, est[, .(id, ambito)], by = "id")
mensual_agr <- mensual[mes_valido == TRUE & ambito %in% c("Península", "Canarias"),
                       .(anom_tmed = mean(anom_tmed), anom_tmax = mean(anom_tmax),
                         anom_tmin = mean(anom_tmin), n_estaciones = .N), by = .(ambito, anio, mes)]
setorder(mensual_agr, ambito, anio, mes)

# Estaciones del año (diciembre se asigna al invierno del año siguiente)
mensual_agr[, estacion := fcase(mes %in% c(12, 1, 2), "Invierno", mes %in% 3:5, "Primavera",
                                mes %in% 6:8, "Verano", default = "Otoño")]
mensual_agr[, anio_est := fifelse(mes == 12, anio + 1L, anio)]
estacional <- mensual_agr[, .(anom_tmed = mean(anom_tmed), n_meses = .N), by = .(ambito, estacion, anio = anio_est)][
  n_meses == 3 & anio >= 1961 & anio <= 2025]

# --- 5. Tendencias por estación y variable ------------------------------------
tendencia <- function(anio, y) {
  ok <- !is.na(y)
  anio <- anio[ok]; y <- y[ok]
  if (length(y) < 30) return(list(sen_decada = NA_real_, p_mk = NA_real_, mco_decada = NA_real_, n = length(y)))
  # Pendiente de Sen = mediana de las pendientes entre todos los pares de años
  # con dato. Se calcula a mano con los años reales, así los huecos de la
  # serie no se "rellenan" ni se inventan valores.
  pares <- outer(y, y, "-") / outer(anio, anio, "-")
  sen <- median(pares[upper.tri(pares)], na.rm = TRUE)
  mk  <- mk.test(y)                                  # Mann-Kendall sobre la secuencia observada
  list(sen_decada = 10 * sen, p_mk = mk$p.value,
       mco_decada = 10 * unname(coef(lm(y ~ anio))[2]), n = length(y))
}
tend <- rbindlist(lapply(vars, function(v) {
  anual[, c(list(variable = v), tendencia(anio, get(v))), by = .(id)]
}))
periodos <- rbindlist(lapply(vars, function(v) {
  anual[, .(variable = v,
            media_1961_1990 = mean(get(v)[anio %in% REF]),
            media_1996_2025 = mean(get(v)[anio %in% RECIE])), by = id]
}))
tend <- merge(tend, periodos, by = c("id", "variable"))
tend[, diferencia := media_1996_2025 - media_1961_1990]
tend[, significativa := p_mk < 0.05]
tend <- merge(est[, .(id, nombre, provincia, comunidad, zona, entorno, ambito, lat, lon, altitud)], tend, by = "id")
setorder(tend, variable, -sen_decada)

# Tendencia del agregado peninsular
tend_agr <- rbindlist(lapply(vars, function(v) {
  agregado[, c(list(variable = v), tendencia(anio, get(v))), by = ambito]
}))

# --- 6. Récords por estación --------------------------------------------------
rec_max <- diario[!is.na(tmax), .SD[which.max(tmax)], by = id][, .(id, tmax_record = tmax, fecha_tmax_record = fecha)]
rec_tmin_alta <- diario[!is.na(tmin), .SD[which.max(tmin)], by = id][, .(id, tmin_max_record = tmin, fecha_tmin_max_record = fecha)]
records <- merge(rec_max, rec_tmin_alta, by = "id")
records <- merge(est[, .(id, nombre)], records, by = "id")

# --- 7. Noches tropicales por semana (mapa de calor tipo calendario) ---------
diario[, semana := pmin(52L, (yday(fecha) - 1L) %/% 7L + 1L)]
semanal <- diario[anio_valido == TRUE & !is.na(tmin), .(noches_trop = sum(tmin >= 20), dias = .N,
                                                       dias_35 = sum(tmax >= 35, na.rm = TRUE)),
                  by = .(id, anio, semana)]

# --- 8. Resumen por estación (una fila por estación: mapas y Tableau) --------
ancho <- dcast(tend, id ~ variable, value.var = c("sen_decada", "p_mk", "media_1961_1990", "media_1996_2025", "diferencia"))
resumen <- merge(est, ancho, by = "id")
resumen <- merge(resumen, records[, !"nombre"], by = "id")

# --- 9. Guardado --------------------------------------------------------------
fwrite(anual,       file.path(dir_proc, "anual_estacion.csv"))
fwrite(mensual[, .(id, anio, mes, dias, tmed, tmax, tmin, anom_tmed, anom_tmax, anom_tmin,
                   noches_trop, dias_35, mes_valido)], file.path(dir_proc, "mensual_estacion.csv.gz"))
fwrite(agregado,    file.path(dir_proc, "serie_agregada.csv"))
fwrite(mensual_agr, file.path(dir_proc, "mensual_agregada.csv"))
fwrite(estacional,  file.path(dir_proc, "estacional_agregada.csv"))
fwrite(tend,        file.path(dir_proc, "tendencias_estacion.csv"))
fwrite(tend_agr,    file.path(dir_proc, "tendencias_agregado.csv"))
fwrite(semanal,     file.path(dir_proc, "semanal_estacion.csv.gz"))
fwrite(resumen,     file.path(dir_proc, "resumen_estacion.csv"))

# --- 10. Cifras clave para el relato (se imprimen para revisarlas) ----------
pen <- agregado[ambito == "Península"]
cat("\n== España peninsular ==\n")
print(tend_agr[ambito == "Península", .(variable, sen_decada = round(sen_decada, 3), p_mk = signif(p_mk, 2), n)])
cat("Anomalía media 1996-2025 vs 1961-1990: ", round(pen[anio %in% RECIE, mean(anom_tmed)], 2), " °C\n")
cat("10 años más cálidos: ", paste(pen[order(-anom_tmed)][1:10, paste0(anio, " (", sprintf("%+.2f", anom_tmed), ")")], collapse = ", "), "\n")
cat("5 años más fríos: ", paste(pen[order(anom_tmed)][1:5, paste0(anio, " (", sprintf("%+.2f", anom_tmed), ")")], collapse = ", "), "\n")
cat("Noches tropicales (media estaciones) 1961-1990: ", round(pen[anio %in% REF, mean(noches_trop)], 1),
    " | 1996-2025: ", round(pen[anio %in% RECIE, mean(noches_trop)], 1), "\n")
cat("Días >= 35 (media estaciones) 1961-1990: ", round(pen[anio %in% REF, mean(dias_35)], 1),
    " | 1996-2025: ", round(pen[anio %in% RECIE, mean(dias_35)], 1), "\n")
cat("\n== Estacional (Península) — tendencia °C/década ==\n")
print(estacional[ambito == "Península", c(list(n = .N), tendencia(anio, anom_tmed)), by = estacion])
message("Minado completado.")
