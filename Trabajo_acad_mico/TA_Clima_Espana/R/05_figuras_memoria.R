# =============================================================================
# FIGURAS ESTÁTICAS DE LA MEMORIA (ggplot2)
# Trabajo académico de Visualización · "¿Se está calentando España?"
# -----------------------------------------------------------------------------
# Cada figura ilustra una fase del proceso. Usan el mismo estilo que el
# dashboard (R/00_estilo.R): misma paleta divergente, misma tipografía y
# títulos que enuncian el mensaje en vez de describir el gráfico.
#
# Ejecutar desde la carpeta del proyecto:  Rscript R/05_figuras_memoria.R
# =============================================================================

suppressPackageStartupMessages({
  library(data.table)
  library(patchwork)
  library(ggrepel)
  library(ggtext)
})
source("R/00_estilo.R")

dir_p <- file.path("datos", "procesados")
dir_f <- file.path("memoria", "figuras")
dir.create(dir_f, recursive = TRUE, showWarnings = FALSE)

guarda <- function(g, nombre, ancho = 17, alto = 9) {
  ggsave(file.path(dir_f, nombre), g, width = ancho, height = alto, units = "cm",
         dpi = 220, device = ragg::agg_png, bg = "white")
  cat("  ·", nombre, "\n")
}
FUENTE <- "Fuente: NOAA GHCN-Daily (observatorios principales de AEMET). Elaboración propia."

agr   <- fread(file.path(dir_p, "serie_agregada.csv"))[ambito == "Península"]
res   <- fread(file.path(dir_p, "resumen_estacion.csv"), encoding = "UTF-8")[incluida == TRUE]
tend  <- fread(file.path(dir_p, "tendencias_estacion.csv"), encoding = "UTF-8")
estac <- fread(file.path(dir_p, "estacional_agregada.csv"))[ambito == "Península"]
cand  <- fread(file.path("datos", "raw", "estaciones_candidatas.csv"), encoding = "UTF-8")
LIM <- 2.3   # límite simétrico de la escala divergente (|anomalía| máxima ≈ 2,2 °C)

# Pendiente de Sen (mediana de las pendientes entre todos los pares de años), °C por década
sen <- function(x, y) {
  ok <- !is.na(y); x <- x[ok]; y <- y[ok]
  i <- combn(length(x), 2)
  10 * median((y[i[2, ]] - y[i[1, ]]) / (x[i[2, ]] - x[i[1, ]]))
}
cat("Figuras:\n")

# --- F0 · Portada: las franjas sin texto, a sangre (ancho A4) ----------------
f0 <- ggplot(agr, aes(anio, 1, fill = anom_tmed)) +
  geom_tile(width = 1, height = 1) +
  scale_fill_gradientn(colours = rdbu, limits = c(-LIM, LIM), guide = "none") +
  scale_x_continuous(expand = c(0, 0)) + scale_y_continuous(expand = c(0, 0)) +
  theme_void() + theme(plot.margin = margin(0, 0, 0, 0))
guarda(f0, "f00_portada_franjas.png", ancho = 21, alto = 9.2)

# --- F1 · Franjas de calentamiento (representación: elipsis) -----------------
f1 <- ggplot(agr, aes(anio, 1, fill = anom_tmed)) +
  geom_tile(width = 1, height = 1) +
  scale_fill_gradientn(colours = rdbu, limits = c(-LIM, LIM), guide = "none") +
  scale_x_continuous(breaks = c(1961, 1975, 1990, 2005, 2025), expand = c(0, 0)) +
  scale_y_continuous(expand = c(0, 0)) +
  labs(title = "Sesenta y cinco años en sesenta y cinco franjas",
       subtitle = "España peninsular. Cada franja es un año: azul, más frío que la media de 1961–1990;\nrojo, más cálido. Los cuatro más cálidos son los cuatro últimos (2022–2025)",
       x = NULL, y = NULL, caption = FUENTE) +
  tema_ta() +
  theme(axis.text.y = element_blank(), panel.grid = element_blank(), panel.grid.major = element_blank(), axis.ticks.x = element_line(colour = col$eje))
guarda(f1, "f01_franjas.png", alto = 7)

# --- F2 · Anomalía anual con media móvil -------------------------------------
n_desde91 <- agr[anio >= 1991, sum(anom_tmed > 0)]; t_desde91 <- agr[anio >= 1991, .N]
extremos <- rbind(agr[which.min(anom_tmed)], agr[which.max(anom_tmed)])
extremos[, txt := sprintf("%d: %s °C", anio, signo(anom_tmed, 1))]
f2 <- ggplot(agr, aes(anio, anom_tmed)) +
  annotate("rect", xmin = 1960.5, xmax = 1990.5, ymin = -Inf, ymax = Inf, fill = "#f3f3f3") +
  annotate("text", x = 1975.5, y = 2.25, label = "Periodo de referencia 1961–1990", colour = col$texto2, size = 3, family = fuente_r) +
  geom_hline(yintercept = 0, colour = col$texto2, linewidth = 0.4) +
  geom_col(aes(fill = anom_tmed), width = 0.75) +
  geom_line(aes(y = anom_tmed_mm11), colour = col$texto, linewidth = 0.8, na.rm = TRUE) +
  geom_text(data = extremos, aes(label = txt, vjust = ifelse(anom_tmed > 0, -0.6, 1.5)),
            size = 3.1, colour = col$texto, family = fuente_r, fontface = "bold") +
  annotate("text", x = 2009, y = 1.62, label = "media móvil de 11 años", colour = col$texto, size = 3, family = fuente_r, hjust = 1) +
  scale_fill_gradientn(colours = rdbu, limits = c(-LIM, LIM), guide = "none") +
  scale_x_continuous(breaks = seq(1965, 2025, 10), expand = c(0.01, 0)) +
  scale_y_continuous(labels = function(x) signo(x, 0), breaks = -1:2, limits = c(-1.4, 2.6)) +
  labs(title = sprintf("Desde 1991, %d de cada %d años han sido más cálidos que la referencia", n_desde91, t_desde91),
       subtitle = "Anomalía de la temperatura media anual en España peninsular respecto a 1961–1990 (°C)",
       x = NULL, y = NULL, caption = FUENTE) +
  tema_ta() + theme(panel.grid.major.x = element_blank())
guarda(f2, "f02_anomalia_anual.png", alto = 9.5)

# --- F3 · Mapa de tendencias por observatorio --------------------------------
esp <- mapa_espana(); vec <- mapa_vecinos()
rd <- coords_dibujo(res)
rd[, sig := p_mk_tmed < 0.05]
rd[, etiqueta := fifelse(nombre %in% c(rd[order(-sen_decada_tmed)][1:3, nombre], "Tarifa", "León"),
                         sprintf("%s %s", sub(" \\(.*", "", nombre), signo(sen_decada_tmed, 2)), "")]
f3 <- ggplot() +
  geom_sf(data = vec, fill = col$vecinos, colour = "white", linewidth = 0.3) +
  geom_sf(data = esp, fill = col$tierra, colour = "white", linewidth = 0.3) +
  geom_path(data = recuadro_canarias(), aes(x, y), colour = "#b5b5b5", linewidth = 0.3) +
  geom_point(data = rd[sig == TRUE], aes(x, y, fill = sen_decada_tmed, shape = sig), size = 3.2, stroke = 0.5, colour = "white") +
  geom_point(data = rd[sig == FALSE], aes(x, y, fill = sen_decada_tmed, shape = sig), size = 3.4, stroke = 0.7, colour = col$texto) +
  geom_text_repel(data = rd[etiqueta != ""], aes(x, y, label = etiqueta), size = 2.8, family = fuente_r,
                  colour = col$texto, min.segment.length = 0, segment.colour = col$texto2, segment.size = 0.25,
                  box.padding = 0.5, seed = 4,
                  nudge_x = ifelse(rd[etiqueta != ""]$nombre == "Tarifa", 1.3, 0),
                  nudge_y = ifelse(rd[etiqueta != ""]$nombre == "Tarifa", -0.45, 0)) +
  scale_shape_manual(values = c(`TRUE` = 21, `FALSE` = 23), labels = c(`TRUE` = "significativa", `FALSE` = "no significativa (p ≥ 0,05)"),
                     name = NULL) +
  scale_fill_gradientn(colours = rdbu, limits = c(-0.6, 0.6), breaks = seq(-0.6, 0.6, 0.3),
                       labels = function(x) signo(x, 1), name = "°C por década") +
  coord_sf(xlim = EXT_MAPA[1:2], ylim = EXT_MAPA[3:4], expand = FALSE) +
  guides(fill = guide_colourbar(barheight = unit(3.2, "cm"), barwidth = unit(0.3, "cm"), order = 1),
         shape = guide_legend(override.aes = list(fill = c("#f2f2f2", "#d6604d"), colour = c(col$texto, "white")), order = 2)) +
  labs(title = sprintf("Se calientan %d de los %d observatorios", res[p_mk_tmed < 0.05 & sen_decada_tmed > 0, .N], nrow(res)),
       subtitle = "Tendencia de la temperatura media anual, 1961–2025 (pendiente de Sen; test de Mann-Kendall)",
       x = NULL, y = NULL, caption = paste(FUENTE, "Canarias, desplazada.")) +
  tema_ta() +
  theme(axis.text = element_blank(), panel.grid = element_blank(), panel.grid.major = element_blank(), legend.position = "right")
guarda(f3, "f03_mapa_tendencias.png", alto = 11.5)

# --- F4 · Noches tropicales: antes y ahora (diagrama de puntos de Cleveland) ---
nt <- res[, .(nombre = sub(" \\(.*", "", nombre), ini = media_1961_1990_noches_trop, fin = media_1996_2025_noches_trop)]
nt[, nombre := factor(nombre, levels = nombre[order(fin)])]
f4 <- ggplot(nt, aes(y = nombre)) +
  geom_segment(aes(x = ini, xend = fin, yend = nombre), colour = "#d9d9d9", linewidth = 1.1) +
  geom_point(aes(x = ini), colour = col$noche_clara, size = 2.4) +
  geom_point(aes(x = fin), colour = col$noche, size = 2.4) +
  geom_text(data = nt[order(-fin)][1:5], aes(x = fin, label = num(fin, 0)), hjust = -0.6, size = 2.8,
            colour = col$texto, family = fuente_r) +
  scale_x_continuous(expand = expansion(mult = c(0.01, 0.06))) +
  labs(title = "Las noches tropicales se han multiplicado",
       subtitle = sprintf("Noches al año con mínima ≥ 20 °C: <span style='color:%s'>**1961–1990**</span> frente a <span style='color:%s'>**1996–2025**</span>",
                          "#8f8fc0", col$noche),
       x = "noches tropicales al año", y = NULL, caption = FUENTE) +
  tema_ta(10) +
  theme(plot.subtitle = element_markdown(colour = col$texto2), panel.grid.major.y = element_blank(),
        axis.text.y = element_text(size = rel(0.8)))
guarda(f4, "f04_noches_tropicales.png", alto = 15)

# --- F5 · ¿En qué época del año? Tendencia por estación ----------------------
te <- estac[, .(sen = sen(anio, anom_tmed)), by = estacion]
te[, estacion := factor(estacion, levels = estacion[order(sen)])]
f5 <- ggplot(te, aes(sen, estacion)) +
  geom_col(fill = col$calido, width = 0.6) +
  geom_text(aes(label = paste(signo(sen, 2), "°C")), hjust = -0.15, size = 3.2, family = fuente_r, colour = col$texto) +
  scale_x_continuous(expand = expansion(mult = c(0, 0.2)), labels = function(x) num(x, 1)) +
  labs(title = "El verano es la estación que más se calienta",
       subtitle = "Tendencia de la anomalía media estacional, España peninsular 1961–2025 (°C por década)",
       x = NULL, y = NULL, caption = FUENTE) +
  tema_ta() + theme(panel.grid.major.y = element_blank())
guarda(f5, "f05_estaciones_del_anio.png", alto = 6.5)

# --- F6 · Formateado: longitudes con el signo cambiado -----------------------
corr <- res[lon_corregida == TRUE, .(nombre, lat, lon_ok = lon, lon_mal = -lon)]
corr <- rbind(corr, cand[grepl("TORREVIEJA", nombre, ignore.case = TRUE),
                         .(nombre = "Torrevieja", lat, lon_ok = -abs(lon), lon_mal = abs(lon))], fill = TRUE)
corr[, nombre := sub(" \\(.*", "", nombre)]
f6 <- ggplot() +
  geom_sf(data = vec, fill = col$vecinos, colour = "white", linewidth = 0.3) +
  geom_sf(data = esp, fill = col$tierra, colour = "white", linewidth = 0.4) +
  geom_segment(data = corr, aes(x = lon_mal, y = lat, xend = lon_ok + 0.05, yend = lat),
               arrow = arrow(length = unit(0.16, "cm"), type = "closed"), colour = col$texto2, linewidth = 0.35) +
  geom_point(data = corr, aes(lon_mal, lat), shape = 21, fill = "white", colour = col$texto2, size = 2.6) +
  geom_point(data = corr, aes(lon_ok, lat), shape = 21, fill = col$calido, colour = "white", size = 2.8) +
  geom_text(data = corr, aes(lon_mal, lat, label = nombre), hjust = -0.25, size = 3, family = fuente_r, colour = col$texto) +
  coord_sf(xlim = c(-2.6, 1.9), ylim = c(37.4, 40.0), expand = FALSE) +
  labs(title = "Cuatro observatorios estaban en el mar",
       subtitle = "Posición publicada en GHCN-D (blanco) y posición corregida\nal invertir el signo de la longitud (rojo)",
       x = NULL, y = NULL, caption = "Detección: el punto no cae dentro de España, pero su simétrico sí.") +
  tema_ta() + theme(axis.text = element_blank(), panel.grid = element_blank(), panel.grid.major = element_blank())
guarda(f6, "f06_longitudes.png", ancho = 12.5, alto = 11)

# --- F7 · Filtrado → minado → filtrado: la bandera «O» de Valencia -----------
bruto <- fread(file.path("datos", "raw", "SP000008416.csv.gz"), header = FALSE,
               col.names = c("id", "fecha", "elemento", "valor", "mflag", "qflag", "sflag", "hora"))
v <- bruto[elemento == "TMAX" & fecha >= 20230701 & fecha <= 20230831]
v[, `:=`(fecha = as.IDate(as.character(fecha), "%Y%m%d"), tmax = valor / 10, qflag = fifelse(is.na(qflag), "", qflag))]
marcado <- v[qflag == "O"]
f7 <- ggplot(v, aes(fecha, tmax)) +
  geom_line(colour = col$contexto, linewidth = 0.6) +
  geom_point(data = v[qflag == ""], colour = col$texto2, size = 1) +
  geom_point(data = marcado, colour = col$calido, size = 3) +
  annotate("text", x = marcado$fecha[1] - 2, y = marcado$tmax[1] - 3.2, hjust = 1, vjust = 0.5, size = 3.1, family = fuente_r,
           colour = col$texto, lineheight = 0.95,
           label = sprintf("10/08/2023: %s °C\nGHCN-D lo marca como «atípico» (O).\nAEMET lo confirma: el valor más alto\nde la ciudad desde 1869. Se conserva.",
                           num(marcado$tmax[1], 1))) +
  scale_y_continuous(labels = function(x) paste0(x, " °C")) +
  scale_x_date(date_labels = "%d/%m", date_breaks = "2 weeks") +
  labs(title = "Un «atípico» que es justo lo que se quiere estudiar",
       subtitle = "Temperatura máxima diaria en Valencia, julio y agosto de 2023 (datos brutos de GHCN-D)",
       x = NULL, y = NULL, caption = "Fuente: NOAA GHCN-Daily; AEMET, Resumen mensual climatológico de agosto de 2023.") +
  tema_ta()
guarda(f7, "f07_bandera_O_valencia.png", alto = 8.5)

# --- F8 · Refinado: el mismo gráfico antes y después -------------------------
antes <- ggplot(agr, aes(anio, anom_tmed, fill = anom_tmed)) +
  geom_col() +
  scale_fill_gradientn(colours = rainbow(7)) +
  labs(title = "Antes: primer borrador") +
  theme_gray(base_size = 9)
despues <- ggplot(agr, aes(anio, anom_tmed, fill = anom_tmed)) +
  geom_hline(yintercept = 0, colour = col$texto2, linewidth = 0.3) +
  geom_col(width = 0.75) +
  geom_line(aes(y = anom_tmed_mm11), colour = col$texto, linewidth = 0.6, na.rm = TRUE) +
  annotate("text", x = 2021, y = 2.55, label = "2022–2025: los\ncuatro más cálidos", hjust = 1, size = 2.5,
           family = fuente_r, colour = col$texto, lineheight = 0.9) +
  scale_fill_gradientn(colours = rdbu, limits = c(-LIM, LIM), guide = "none") +
  scale_y_continuous(labels = function(x) signo(x, 0), limits = c(-1.3, 2.7)) +
  scale_x_continuous(breaks = c(1961, 1990, 2025)) +
  labs(title = "Después: España se calienta",
       subtitle = "Anomalía respecto a 1961–1990 (°C)", x = NULL, y = NULL) +
  tema_ta(9) + theme(panel.grid.major.x = element_blank())
f8 <- antes + despues + plot_annotation(caption = FUENTE, theme = theme(plot.caption = element_text(colour = col$texto2, size = 7, family = fuente_r)))
guarda(f8, "f08_refinado_antes_despues.png", alto = 7.5)

# --- F9 · Veracidad: ¿isla de calor? máximas frente a mínimas -----------------
ur <- dcast(tend[variable %in% c("tmax", "tmin")], nombre + entorno + ambito ~ variable, value.var = "sen_decada")
ur[, tipo := fifelse(nombre %in% c("Daroca", "Molina de Aragón"), "Rural", "Ciudad o aeropuerto")]
med_urb <- ur[tipo != "Rural", median(tmin)]
rur <- ur[tipo == "Rural"][order(tmin)]
f9 <- ggplot(ur, aes(tmax, tmin)) +
  geom_abline(slope = 1, intercept = 0, colour = col$eje, linetype = "dashed", linewidth = 0.4) +
  annotate("text", x = 0.6, y = 0.62, label = "mínimas = máximas", angle = 32, size = 2.7, colour = col$texto2, family = fuente_r) +
  geom_point(data = ur[tipo != "Rural"], colour = col$contexto, size = 2.2) +
  geom_point(data = ur[tipo == "Rural"], colour = col$calido, size = 3) +
  geom_text_repel(data = ur[tipo == "Rural"], aes(label = nombre), size = 3, family = fuente_r, colour = col$calido,
                  nudge_y = -0.06, seed = 2) +
  coord_equal(xlim = c(0, 0.7), ylim = c(0, 0.7)) +
  scale_x_continuous(labels = function(x) num(x, 1)) + scale_y_continuous(labels = function(x) num(x, 1)) +
  labs(title = "En el campo, las mínimas suben menos",
       subtitle = sprintf("Tendencia de máximas y mínimas por observatorio (°C por década).<br>Mínimas: mediana de ciudades y aeropuertos (gris) %s;<br>observatorios rurales (<span style='color:#b2182b'>**rojo**</span>) %s y %s",
                          signo(med_urb, 2), signo(rur$tmin[1], 2), signo(rur$tmin[2], 2)),
       x = "tendencia de las máximas", y = "tendencia de las mínimas", caption = FUENTE) +
  tema_ta() + theme(plot.subtitle = element_markdown(colour = col$texto2, lineheight = 1.2))
guarda(f9, "f09_isla_de_calor.png", ancho = 13, alto = 13)

cat("Listo.\n")
