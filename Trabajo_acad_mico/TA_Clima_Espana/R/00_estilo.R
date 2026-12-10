# =============================================================================
# ESTILO COMÚN (fase de REFINADO)
# Paleta, tipografía, tema de ggplot2 y mapa base compartidos por el
# dashboard de R y las figuras de la memoria, para que todo el trabajo hable
# el mismo "idioma visual".
# =============================================================================

suppressPackageStartupMessages({
  library(ggplot2)
  library(sf)
  library(rnaturalearth)
})

# --- Tipografía ----------------------------------------------------------------
# Una sola familia de palo seco (legible en pantalla y en tamaños pequeños).
fuente_web <- "'Segoe UI', system-ui, -apple-system, Roboto, 'Helvetica Neue', Arial, sans-serif"
fuente_r   <- "Segoe UI"

# --- Tintas y superficie ------------------------------------------------------
col <- list(
  texto      = "#191919",   # tinta principal
  texto2     = "#5f5f5f",   # tinta secundaria (ejes, subtítulos, leyendas)
  rejilla    = "#e7e7e7",   # rejilla: línea fina, recesiva
  eje        = "#c2c2c2",
  fondo      = "#ffffff",
  contexto   = "#c9c9c9",   # series de contexto (énfasis: una en color, el resto en gris)
  tierra     = "#ebe8e4",   # España en los mapas (figura)
  vecinos    = "#f6f5f3",   # países vecinos (fondo)
  borde      = "#ffffff",
  # Codificación semántica del trabajo (pares validados para daltonismo con
  # el validador OKLab de la skill dataviz: noche/día y costa/interior pasan)
  calido     = "#b2182b",   # acento "más cálido" (extremo cálido de RdBu)
  frio       = "#2166ac",   # extremo frío de RdBu
  noche      = "#6a51a3",   # noches tropicales  -> morado (noche)
  noche_clara= "#bcbddc",
  dia        = "#d94801",   # días de calor >= 35 °C -> naranja (sol)
  dia_claro  = "#fdbe85",
  costa      = "#0b7fa8",   # entorno costa (mar)
  interior   = "#b5562a"    # entorno interior (tierra)
)

# Divergente para anomalías y tendencias: ColorBrewer RdBu (11 clases),
# invertida (azul = más frío, rojo = más cálido) con el centro gris claro en 0.
rdbu <- c("#053061", "#2166ac", "#4393c3", "#92c5de", "#d1e5f0", "#f7f7f7",
          "#fddbc7", "#f4a582", "#d6604d", "#b2182b", "#67001f")
# Secuenciales de un solo tono (claro -> oscuro)
morados  <- c("#fcfbfd", "#efedf5", "#dadaeb", "#bcbddc", "#9e9ac8", "#807dba", "#6a51a3", "#54278f", "#3f007d")
naranjas <- c("#fff5eb", "#fee6ce", "#fdd0a2", "#fdae6b", "#fd8d3c", "#f16913", "#d94801", "#a63603", "#7f2704")

# Escala de colores de plotly a partir de un vector de colores
escala_plotly <- function(cols) {
  lapply(seq_along(cols), function(i) list((i - 1) / (length(cols) - 1), cols[i]))
}

# --- Formato numérico en español ---------------------------------------------
num <- function(x, d = 1) formatC(x, format = "f", digits = d, big.mark = ".", decimal.mark = ",")
signo <- function(x, d = 1) paste0(ifelse(x > 0, "+", ifelse(x < 0, "−", "")), num(abs(x), d))

# --- Tema de ggplot2 ------------------------------------------------------------
tema_ta <- function(base = 11) {
  # Se usa "+" (y no %+replace%) para heredar la familia y el tamaño base en
  # todos los textos: con %+replace% el título perdía la tipografía.
  theme_minimal(base_size = base, base_family = fuente_r) +
    theme(
      text             = element_text(colour = col$texto, family = fuente_r),
      plot.title       = element_text(face = "bold", size = rel(1.25), hjust = 0, margin = margin(b = 4)),
      plot.subtitle    = element_text(colour = col$texto2, size = rel(0.95), hjust = 0, margin = margin(b = 10)),
      plot.caption     = element_text(colour = col$texto2, size = rel(0.75), hjust = 0, margin = margin(t = 10)),
      plot.title.position   = "plot",
      plot.caption.position = "plot",
      axis.title       = element_text(colour = col$texto2, size = rel(0.85)),
      axis.text        = element_text(colour = col$texto2, size = rel(0.85)),
      panel.grid.major = element_line(colour = col$rejilla, linewidth = 0.3),
      panel.grid.minor = element_blank(),
      legend.title     = element_text(colour = col$texto2, size = rel(0.85)),
      legend.text      = element_text(colour = col$texto2, size = rel(0.8)),
      strip.text       = element_text(face = "bold", hjust = 0, size = rel(0.9)),
      plot.margin      = margin(12, 14, 10, 12)
    )
}

# --- Mapa base: provincias de España con Canarias en recuadro ---------------
# Canarias se traslada (como en los mapas del INE) para que la Península se
# vea a una escala útil. El desplazamiento se aplica igual a las estaciones.
DESPLAZA_CANARIAS <- c(5.2, 7.1)

mapa_espana <- function(tolerancia_m = 700) {
  sp <- ne_states(country = "Spain", returnclass = "sf")
  sp <- st_make_valid(sp[, c("name_es", "region")])
  sp <- st_transform(st_simplify(st_transform(sp, 25830), dTolerance = tolerancia_m,
                                 preserveTopology = TRUE), 4326)
  can <- sp$region == "Canary Is."
  geom <- st_geometry(sp)
  geom[can] <- geom[can] + DESPLAZA_CANARIAS
  st_geometry(sp) <- st_sfc(geom, crs = 4326)
  solo_poligonos(sp)
}

# Deja solo polígonos (MULTIPOLYGON): st_make_valid/st_crop pueden devolver
# colecciones mixtas que plotly no sabe dibujar.
solo_poligonos <- function(x) {
  x <- suppressWarnings(st_collection_extract(st_make_valid(x), "POLYGON"))
  x <- x[!st_is_empty(x), ]
  suppressWarnings(st_cast(x, "MULTIPOLYGON"))
}

mapa_vecinos <- function() {
  v <- ne_countries(scale = 50, returnclass = "sf",
                    country = c("Portugal", "France", "Andorra", "Morocco", "Algeria"))
  v <- suppressWarnings(st_crop(st_make_valid(v[, "name"]), xmin = -10.5, xmax = 5, ymin = 33.6, ymax = 44.6))
  solo_poligonos(v)
}

# Recuadro de Canarias (en coordenadas desplazadas)
recuadro_canarias <- function() {
  data.frame(x = c(-13.4, -7.9, -7.9, -13.4, -13.4), y = c(34.45, 34.45, 36.75, 36.75, 34.45))
}

# Coordenadas de dibujo de las estaciones (Canarias desplazada)
coords_dibujo <- function(df) {
  can <- df$ambito == "Canarias"
  df$x <- df$lon + ifelse(can, DESPLAZA_CANARIAS[1], 0)
  df$y <- df$lat + ifelse(can, DESPLAZA_CANARIAS[2], 0)
  df
}

# Proporción de aspecto: en lat. 40° N un grado de longitud mide cos(40°) de
# uno de latitud. Se corrige para no "estirar" la Península.
ASPECTO_MAPA <- 1 / cos(40 * pi / 180)

# --- Mapa base como imagen (para plotly) --------------------------------------
# Las provincias y los países vecinos se dibujan una vez como PNG en lon/lat
# lineales y se colocan de fondo (layout.images) en los mapas interactivos.
# Así cada mapa de plotly tiene una sola traza (las estaciones), que puede
# enlazarse con crosstalk, y el HTML pesa menos que con cientos de polígonos.
EXT_MAPA <- c(xmin = -13.6, xmax = 4.6, ymin = 34.3, ymax = 44.1)

png_mapa_base <- function(archivo, ancho_px = 1600) {
  a_df <- function(g) {
    co <- as.data.frame(st_coordinates(g))
    co$pol <- paste(co$L3, co$L2)        # cada polígono (parte de multipolígono)
    co                                    # L1 = anillo (permite huecos)
  }
  sp <- a_df(mapa_espana()); ve <- a_df(mapa_vecinos()); caja <- recuadro_canarias()
  g <- ggplot() +
    geom_polygon(data = ve, aes(X, Y, group = pol, subgroup = L1), fill = col$vecinos, colour = "#ffffff", linewidth = 0.5) +
    geom_polygon(data = sp, aes(X, Y, group = pol, subgroup = L1), fill = col$tierra, colour = "#ffffff", linewidth = 0.55) +
    geom_path(data = caja, aes(x, y), colour = "#b5b5b5", linewidth = 0.5) +
    coord_cartesian(xlim = EXT_MAPA[1:2], ylim = EXT_MAPA[3:4], expand = FALSE) +
    theme_void() + theme(plot.margin = margin(0, 0, 0, 0))
  ratio  <- (EXT_MAPA[["xmax"]] - EXT_MAPA[["xmin"]]) / ((EXT_MAPA[["ymax"]] - EXT_MAPA[["ymin"]]) * ASPECTO_MAPA)
  ggsave(archivo, g, width = ancho_px / 200, height = ancho_px / ratio / 200, dpi = 200, bg = "transparent")
  archivo
}
