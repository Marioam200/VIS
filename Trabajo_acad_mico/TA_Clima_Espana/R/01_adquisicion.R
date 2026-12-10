# =============================================================================
# FASE 1 · ADQUISICIÓN
# Trabajo académico de Visualización · "¿Se está calentando España?"
# -----------------------------------------------------------------------------
# Fuente: NOAA NCEI · Global Historical Climatology Network – Daily (GHCN-D)
#   https://www.ncei.noaa.gov/products/land-based-station/global-historical-climatology-network-daily
# Las series españolas de GHCN-D proceden de los observatorios principales de
# AEMET (vía ECA&D y el intercambio SYNOP/CLIMAT de la OMM).
#
# Qué hace este script:
#   1. Descarga el catálogo de estaciones (ghcnd-stations.txt) y el inventario
#      de variables (ghcnd-inventory.txt).
#   2. Selecciona las estaciones de España ("SP") que tienen temperatura máxima
#      (TMAX) y mínima (TMIN) desde 1961 o antes y hasta 2025 o después.
#   3. Descarga el fichero diario de cada estación (by_station/<ID>.csv.gz).
#
# Ejecutar desde la carpeta del proyecto (TA_Clima_Espana):
#   Rscript R/01_adquisicion.R
# =============================================================================

# En algunos equipos Windows la comprobación de revocación SSL falla.
Sys.setenv(R_LIBCURL_SSL_REVOKE_BEST_EFFORT = "TRUE")
options(timeout = 600)

dir_raw <- file.path("datos", "raw")
dir.create(dir_raw, recursive = TRUE, showWarnings = FALSE)

url_base <- "https://www.ncei.noaa.gov/pub/data/ghcn/daily"

# Descarga con reintentos: el servidor de NOAA corta a veces la conexión.
# Si un intento falla se borra el fichero parcial para no dejar datos corruptos.
descargar <- function(url, destino, intentos = 5) {
  if (file.exists(destino)) return(invisible(destino))
  for (i in seq_len(intentos)) {
    message("Descargando ", basename(destino), if (i > 1) paste0(" (intento ", i, ")"))
    ok <- tryCatch({
      download.file(url, destino, mode = "wb", quiet = TRUE, method = "libcurl")
      TRUE
    }, error = function(e) FALSE, warning = function(w) FALSE)
    if (ok && file.exists(destino) && file.size(destino) > 0) return(invisible(destino))
    if (file.exists(destino)) file.remove(destino)
    Sys.sleep(5 * i)
  }
  stop("No se pudo descargar ", url)
}

# --- 1. Catálogo e inventario -------------------------------------------------
f_est <- descargar(file.path(url_base, "ghcnd-stations.txt"),  file.path(dir_raw, "ghcnd-stations.txt"))
f_inv <- descargar(file.path(url_base, "ghcnd-inventory.txt"), file.path(dir_raw, "ghcnd-inventory.txt"))

# Ficheros de anchura fija (columnas documentadas en el readme de GHCN-D).
# Se leen como texto, se conservan solo las líneas de España ("SP") y se cortan
# por posición: es más rápido y robusto que read.fwf con 130.000 estaciones.
lineas_est <- readLines(f_est, warn = FALSE)
lineas_est <- lineas_est[startsWith(lineas_est, "SP")]
estaciones <- data.frame(
  id     = substr(lineas_est, 1, 11),
  lat    = as.numeric(substr(lineas_est, 13, 20)),
  lon    = as.numeric(substr(lineas_est, 22, 30)),
  elev   = as.numeric(substr(lineas_est, 32, 37)),
  nombre = trimws(substr(lineas_est, 42, 71)),
  wmo    = trimws(substr(lineas_est, 81, 85))
)

lineas_inv <- readLines(f_inv, warn = FALSE)
lineas_inv <- lineas_inv[startsWith(lineas_inv, "SP")]
inventario <- data.frame(
  id       = substr(lineas_inv, 1, 11),
  elemento = substr(lineas_inv, 32, 35),
  desde    = as.integer(substr(lineas_inv, 37, 40)),
  hasta    = as.integer(substr(lineas_inv, 42, 45))
)

# --- 2. Selección de estaciones con series largas ----------------------------
larga <- function(elem) {
  x <- inventario[inventario$elemento == elem & inventario$desde <= 1961 & inventario$hasta >= 2025, ]
  x$id
}
ids <- intersect(larga("TMAX"), larga("TMIN"))
candidatas <- estaciones[estaciones$id %in% ids, ]
message(nrow(candidatas), " estaciones con TMAX y TMIN entre 1961 y 2025")

write.csv(candidatas, file.path(dir_raw, "estaciones_candidatas.csv"), row.names = FALSE)

# --- 3. Descarga de las series diarias ---------------------------------------
for (id in candidatas$id) {
  descargar(file.path(url_base, "by_station", paste0(id, ".csv.gz")),
            file.path(dir_raw, paste0(id, ".csv.gz")))
}

# Registro de la descarga (trazabilidad de la fase de adquisición)
writeLines(c(
  paste("Fecha de descarga:", format(Sys.time(), "%Y-%m-%d %H:%M %Z")),
  paste("Fuente:", url_base),
  paste("Estaciones descargadas:", nrow(candidatas))
), file.path(dir_raw, "LEEME_descarga.txt"))

message("Adquisición completada.")
