# =============================================================================
# FASES 2 y 3 · FORMATEADO y FILTRADO
# Trabajo académico de Visualización · "¿Se está calentando España?"
# -----------------------------------------------------------------------------
# FORMATEADO: dar estructura y significado a los datos brutos de GHCN-D
#   · Formato largo (una fila por estación, día y variable) -> formato ancho
#     (una fila por estación y día con tmax, tmin y prcp).
#   · Unidades: GHCN-D guarda décimas de °C y décimas de mm -> °C y mm.
#   · Tipos: fecha como Date, año y mes como enteros.
#   · Corrección de coordenadas: algunas longitudes vienen con el signo
#     cambiado (estaciones al oeste del meridiano de Greenwich en la costa
#     mediterránea). Se detectan comprobando si el punto cae dentro de España.
#   · Metadatos legibles: nombre, provincia, comunidad, zona climática y
#     entorno (costa a <= 20 km del mar / interior).
#
# FILTRADO: quedarnos solo con lo que responde a la pregunta
#   · Variables: temperatura máxima y mínima (la precipitación se conserva
#     solo como dato auxiliar; no forma parte de la pregunta).
#   · Periodo: años completos 1961-2025 (2026 está incompleto).
#   · Calidad: se descartan los valores marcados por los controles de
#     calidad de GHCN-D (QFLAG: duplicados, consistencia interna, espacial,
#     rachas...) y los días con tmax < tmin. EXCEPCIÓN (decisión tomada al
#     iterar desde el minado): se conservan los marcados "O" (atípico
#     climatológico), porque son episodios de calor reales -p. ej., los
#     44,5 °C de Valencia el 10/08/2023, documentados por AEMET- y quitarlos
#     rebajaría justo los extremos que estudia el trabajo.
#   · Completitud: un año es válido si tiene >= 330 días con tmax y tmin y
#     ningún mes con menos de 20 días (un mes ausente sesgaría la media
#     anual). Una estación entra si tiene >= 50 de 65 años válidos (77 %),
#     >= 15 de 30 en el periodo de referencia 1961-1990 y >= 7 de 10 en
#     2016-2025.
#   · Duplicados: si hay varias estaciones en la misma ciudad se conserva una.
#
# Ejecutar desde la carpeta del proyecto:  Rscript R/02_formateado_filtrado.R
# =============================================================================

suppressPackageStartupMessages({
  library(data.table)
  library(sf)
  library(rnaturalearth)
})

dir_raw  <- file.path("datos", "raw")
dir_proc <- file.path("datos", "procesados")
dir.create(dir_proc, recursive = TRUE, showWarnings = FALSE)
registro <- character()                       # cuaderno de decisiones
anota <- function(...) { txt <- paste0(...); message(txt); registro <<- c(registro, txt) }

# --- 1. Lectura de los ficheros brutos ---------------------------------------
cand <- fread(file.path(dir_raw, "estaciones_candidatas.csv"), colClasses = c(id = "character"))

lee_estacion <- function(id) {
  x <- fread(file.path(dir_raw, paste0(id, ".csv.gz")), header = FALSE,
             col.names  = c("id", "fecha", "elemento", "valor", "mflag", "qflag", "sflag", "hora"),
             colClasses = c("character", "character", "character", "numeric",
                            "character", "character", "character", "character"))
  x[elemento %in% c("TMAX", "TMIN", "PRCP")]
}
largo <- rbindlist(lapply(cand$id, lee_estacion))
miles <- function(x) format(x, big.mark = ".", decimal.mark = ",")
anota("Registros brutos leídos (TMAX, TMIN, PRCP): ", miles(nrow(largo)))

# --- 2. Control de calidad (QFLAG) -------------------------------------------
largo[is.na(qflag), qflag := ""]
# "O" = falla el control de atípicos climatológicos de GHCN-D. Al revisar los
# récords se vio que esa bandera elimina extremos auténticos (Valencia 44,5 °C
# el 10/08/2023; golpes de poniente y entradas de aire sahariano en Canarias):
# se conservan, siempre que superen los controles físicos del paso 4.
n_o <- largo[qflag == "O", .N]
n_q <- largo[qflag != "" & qflag != "O", .N]
anota("Valores descartados por control de calidad de GHCN-D (QFLAG distinto de \"O\"): ", miles(n_q),
      " (", format(round(100 * n_q / nrow(largo), 2), decimal.mark = ","), " %)")
anota("Valores con bandera \"O\" (atípico climatológico) que se CONSERVAN por ser episodios reales: ", miles(n_o))
largo <- largo[qflag == "" | qflag == "O"]

# --- 3. Formato ancho, unidades y tipos --------------------------------------
largo[, valor := valor / 10]                  # décimas -> unidades
diario <- dcast(largo, id + fecha ~ elemento, value.var = "valor")
setnames(diario, c("TMAX", "TMIN", "PRCP"), c("tmax", "tmin", "prcp"), skip_absent = TRUE)
diario[, fecha := as.IDate(fecha, format = "%Y%m%d")]
diario[, `:=`(anio = year(fecha), mes = month(fecha))]
rm(largo); invisible(gc())

# Coherencia física: la máxima no puede ser menor que la mínima
n_inc <- diario[!is.na(tmax) & !is.na(tmin) & tmax < tmin, .N]
anota("Días con tmax < tmin (se anulan ambas): ", n_inc)
diario[!is.na(tmax) & !is.na(tmin) & tmax < tmin, `:=`(tmax = NA, tmin = NA)]

# Rango plausible para España (récords oficiales: 47,6 °C / -30 °C aprox.)
n_rango <- diario[(tmax > 50 | tmax < -25) | (tmin > 35 | tmin < -35), .N]
anota("Valores fuera de rango físico (se anulan): ", n_rango)
diario[tmax > 50 | tmax < -25, tmax := NA]
diario[tmin > 35 | tmin < -35, tmin := NA]

# --- 4. Filtrado temporal ----------------------------------------------------
diario <- diario[anio >= 1961 & anio <= 2025]
anota("Periodo conservado: 1961-2025 (años naturales completos; 2026 aún no ha terminado)")

# --- 5. Completitud por estación y año ---------------------------------------
dias_mes <- diario[!is.na(tmax) & !is.na(tmin), .N, by = .(id, anio, mes)]
completo <- dias_mes[, .(dias = sum(N), meses_ok = sum(N >= 20)), by = .(id, anio)]
completo[, valido := dias >= 330 & meses_ok == 12]

resumen <- completo[, .(anios_validos = sum(valido),
                        anios_ref     = sum(valido & anio <= 1990),
                        anios_recien  = sum(valido & anio >= 2016)), by = id]
resumen <- merge(cand[, .(id)], resumen, by = "id", all.x = TRUE)
for (v in c("anios_validos", "anios_ref", "anios_recien")) resumen[is.na(get(v)), (v) := 0L]
resumen[, cumple := anios_validos >= 50 & anios_ref >= 15 & anios_recien >= 7]
anota("Estaciones que cumplen los criterios de completitud: ", resumen[cumple == TRUE, .N],
      " de ", nrow(resumen))

# --- 6. Duplicados en la misma ciudad / comarca -------------------------------
# Se conserva la estación más representativa de cada lugar.
duplicadas <- c(
  SPE00120278 = "Madrid/Barajas: se conserva Madrid-Retiro (centro urbano, serie más larga)",
  SPE00120287 = "Madrid/Cuatro Vientos: duplicado de Madrid",
  SPE00120296 = "Madrid/Getafe: duplicado de Madrid",
  SPE00120305 = "Madrid/Torrejón: duplicado de Madrid",
  SPE00119945 = "Jerez de la Frontera: se conserva Cádiz (capital de provincia)",
  SPE00120503 = "Morón de la Frontera: se conserva Sevilla (capital de provincia)",
  SPW00013024 = "Morón (base aérea): duplicado de Morón",
  SPW00014010 = "Zaragoza (base aérea): duplicado de Zaragoza aeropuerto",
  SPW00013025 = "Rota (base naval): duplicado de Cádiz/Jerez",
  SPE00119981 = "Santander CMT: se conserva Santander/Parayas"
)
resumen[, duplicada := id %in% names(duplicadas)]
for (d in names(duplicadas)) anota("Duplicado descartado ", d, " -> ", duplicadas[[d]])
resumen[, incluida := cumple & !duplicada]

# --- 7. Coordenadas: detección de longitudes con el signo cambiado ------------
espana <- ne_states(country = "Spain", returnclass = "sf")
espana <- st_make_valid(espana)
utm <- 25830                                    # ETRS89 / UTM 30N (metros)
espana_m <- st_transform(espana, utm)
tierra <- st_buffer(st_union(espana_m), 3000)   # 3 km de margen para costas

en_espana <- function(lon, lat) {
  p <- st_transform(st_as_sf(data.frame(lon = lon, lat = lat), coords = c("lon", "lat"), crs = 4326), utm)
  as.vector(st_intersects(p, tierra, sparse = FALSE))
}
est <- merge(cand, resumen, by = "id")
est[, dentro := en_espana(lon, lat)]
est[, dentro_invertida := en_espana(-lon, lat)]
corregir <- est[dentro == FALSE & dentro_invertida == TRUE, id]
for (i in corregir) anota("Longitud corregida (signo invertido en GHCN-D): ", i, " ",
                          est[id == i, nombre], " ", est[id == i, lon], " -> ", -est[id == i, lon])
est[id %in% corregir, lon := -lon]
if (est[incluida == TRUE & !(dentro | dentro_invertida), .N] > 0)
  warning("Hay estaciones incluidas fuera de España: revisar coordenadas")

# Provincia y comunidad por cruce espacial (punto en polígono)
pts <- st_transform(st_as_sf(est[, .(id, lon, lat)], coords = c("lon", "lat"), crs = 4326), utm)
idx <- st_nearest_feature(pts, espana_m)        # nearest: robusto en puntos de costa
est[, provincia := espana$name_es[idx]]
est[, comunidad := espana$region[idx]]
est[, provincia := fcase(provincia == "La Coruña", "A Coruña",
                         provincia == "Vizcaya",   "Bizkaia",
                         provincia == "Guipúzcoa", "Gipuzkoa",
                         default = provincia)]
est[, comunidad := fcase(comunidad == "Foral de Navarra", "Navarra",
                         comunidad == "Valenciana",       "C. Valenciana",
                         comunidad == "Canary Is.",       "Canarias",
                         comunidad == "Madrid",           "C. de Madrid",
                         comunidad == "Murcia",           "Región de Murcia",
                         default = comunidad)]

# --- 8. Metadatos curados (nombre legible, zona climática y entorno) ---------
# zona: agrupación geográfico-climática en 7 categorías (se usa como filtro,
#       no como color). El entorno (costa / interior) se calcula después a
#       partir de la distancia real a la línea de costa.
meta <- fread(text = "
id|nombre_corto|zona
SP000003195|Madrid (Retiro)|Centro
SP000004452|Badajoz|Sur
SP000006155|Málaga|Mediterráneo
SP000008027|San Sebastián|Norte atlántico
SP000008181|Barcelona|Mediterráneo
SP000008202|Salamanca|Meseta norte
SP000008215|Navacerrada (puerto)|Centro
SP000008280|Albacete|Centro
SP000008410|Córdoba|Sur
SP000008416|Valencia|Mediterráneo
SP000009434|Zaragoza|Valle del Ebro
SP000009981|Tortosa (Obs. del Ebro)|Mediterráneo
SP000060010|Izaña (Tenerife)|Canarias
SPE00101043|Alicante|Mediterráneo
SPE00119711|A Coruña|Norte atlántico
SPE00119729|Santiago de Compostela|Norte atlántico
SPE00119909|Burgos|Meseta norte
SPE00119936|Cádiz|Sur
SPE00119990|Santander|Norte atlántico
SPE00120062|Cuenca|Centro
SPE00120125|Molina de Aragón|Centro
SPE00120161|Huesca|Valle del Ebro
SPE00120188|Logroño|Valle del Ebro
SPE00120224|León|Meseta norte
SPE00120233|Ponferrada|Meseta norte
SPE00120332|Murcia|Mediterráneo
SPE00120341|San Javier (Murcia)|Mediterráneo
SPE00120350|Pamplona|Valle del Ebro
SPE00120413|Vigo|Norte atlántico
SPE00120458|Santa Cruz de Tenerife|Canarias
SPE00120512|Sevilla|Sur
SPE00120521|Soria|Meseta norte
SPE00120530|Reus (Tarragona)|Mediterráneo
SPE00120602|Valladolid|Meseta norte
SPE00120611|Bilbao|Norte atlántico
SPE00120620|Zamora|Meseta norte
SPE00120629|Daroca|Valle del Ebro
SP000060338|Melilla|Mediterráneo
SPE00119963|Tarifa|Sur
SPE00120197|Fuerteventura|Canarias
SP000060040|Lanzarote|Canarias
SPE00120449|La Palma|Canarias
SPE00120467|Tenerife Norte (Los Rodeos)|Canarias
", colClasses = "character")
est <- merge(est, meta, by = "id", all.x = TRUE)
if (est[incluida == TRUE & is.na(nombre_corto), .N] > 0)
  stop("Falta metadato curado para: ", paste(est[incluida == TRUE & is.na(nombre_corto), id], collapse = ", "))

# Entorno: distancia a la línea de costa (Natural Earth 1:10m). Costa <= 20 km.
costa <- st_transform(ne_coastline(scale = 10, returnclass = "sf"), utm)
costa <- st_crop(costa, st_bbox(st_buffer(st_union(espana_m), 50000)))
pts_ok <- st_transform(st_as_sf(est[, .(id, lon, lat)], coords = c("lon", "lat"), crs = 4326), utm)
est[, dist_costa_km := round(apply(st_distance(pts_ok, costa), 1, min) / 1000, 1)]
est[, entorno := fifelse(dist_costa_km <= 20, "Costa", "Interior")]

# Capital de provincia (la estación representa a la capital o a su aeropuerto)
capitales <- c("Madrid (Retiro)", "Badajoz", "Málaga", "San Sebastián", "Barcelona", "Salamanca",
               "Albacete", "Córdoba", "Valencia", "Zaragoza", "Alicante", "A Coruña", "Burgos",
               "Cádiz", "Santander", "Cuenca", "Huesca", "Logroño", "León", "Murcia", "Pamplona",
               "Santa Cruz de Tenerife", "Sevilla", "Soria", "Valladolid", "Bilbao", "Zamora",
               "Santiago de Compostela", "Melilla")
est[, capital := nombre_corto %in% capitales]
# Ámbito (como hace AEMET): la media "España peninsular" no incluye Canarias ni Melilla
est[, ambito := fcase(zona == "Canarias", "Canarias", nombre_corto == "Melilla", "Melilla", default = "Península")]

# --- 9. Salidas ---------------------------------------------------------------
estaciones <- est[, .(id, nombre_ghcn = nombre, nombre = nombre_corto, provincia, comunidad,
                      zona, entorno, dist_costa_km, ambito, capital, lat, lon, altitud = elev,
                      anios_validos, anios_ref, anios_recien, lon_corregida = id %in% corregir,
                      incluida, motivo_exclusion = fcase(
                        duplicada == TRUE, duplicadas[id],
                        cumple == FALSE, "Serie incompleta (no cumple los criterios de completitud)",
                        default = ""))]
setorder(estaciones, -incluida, nombre)
fwrite(estaciones, file.path(dir_proc, "estaciones.csv"))

ids_ok <- estaciones[incluida == TRUE, id]
diario <- diario[id %in% ids_ok]
# Los años no válidos se marcan para que el minado no los use en medias anuales
diario <- merge(diario, completo[, .(id, anio, anio_valido = valido)], by = c("id", "anio"), all.x = TRUE)
diario[is.na(anio_valido), anio_valido := FALSE]
setcolorder(diario, c("id", "fecha", "anio", "mes", "tmax", "tmin", "prcp", "anio_valido"))
setorder(diario, id, fecha)
fwrite(diario, file.path(dir_proc, "clima_diario.csv.gz"))

anota("Estaciones finales: ", length(ids_ok), " | días en la tabla final: ", miles(nrow(diario)))
writeLines(c("# Cuaderno de decisiones · Formateado y filtrado",
             paste("Generado:", format(Sys.time(), "%Y-%m-%d %H:%M")), "", paste("-", registro)),
           file.path(dir_proc, "registro_formateado_filtrado.md"))
message("Formateado y filtrado completados.")
