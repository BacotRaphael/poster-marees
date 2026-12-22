## =============================================================================
## 03_formater_donnees.R : ajoute à la table des marées tout ce dont le graphique
## a besoin (positions, libellés, cycles, phases de lune)
## =============================================================================
## ENTRÉES
##   data/output/marees_bretteville_sur_ay.xlsx          (sortie de 02)
##   data/intermediate/lunes_cabaigne_2027.csv           phases de lune 2027 (type, jour) (sortie de 01)
## SORTIE
##   data/output/marees_bretteville_sur_ay_formatted.xlsx
##
## COLONNES AJOUTÉES (utilisées par 04_graphique_affiche.R)
##   day_period          jour + heure/24  -> abscisse continue du graphique
##   day_formated        initiale du jour en français + n° (« V 1 »)
##   hauteur_label       « 9,1 M » (1 décimale, virgule française)
##   label_pic           texte placé à chaque pic : heure au-dessus de la hauteur
##                       pour une haute, hauteur au-dessus de l'heure pour une basse
##   position_label_pic  y du label de pic (3 m au-dessus d'une haute, 3 m sous une basse)
##   label_day / position_label_day  nom du jour + autant de petits points que de marées
##   cycle_id, within_id un cycle = 1 marée haute + 1 marée basse (2 lignes
##                       consécutives dans l'ordre chronologique) ; within_id = 1 ou 2.
##                       Sert à poser UN rond de coefficient par cycle.
##   coefficient         déjà complet en sortie de 02 (basse mer = coefficient de la
##                       pleine mer de la même demi-journée) ; ici, simple rattrapage
##                       éventuel par le cycle
##   type                phase de lune du jour (NA les autres jours)

library(tidyverse)
library(rio)
library(lubridate)

if (rstudioapi::isAvailable()) setwd(dirname(rstudioapi::getActiveDocumentContext()$path))
source("00_config.R")

## Initiales des jours EN FRANÇAIS, sans dépendre de la locale de R
## (wday(week_start = 1) : 1 = lundi ... 7 = dimanche)
format.day <- function(x) {
  paste0(c("L", "M", "M", "J", "V", "S", "D")[wday(x, week_start = 1)], " ", day(x))
}

marees <- import(f_marees) %>%
  mutate(jour = as.Date(jour, tz = "Europe/Paris")) %>%
  arrange(annee, jour)

marees <- marees %>%
  mutate(
    day_number   = day(jour),
    month        = month(jour),
    year         = year(jour),
    heure_chr    = as.character(heure),
    heure_num    = as.numeric(substr(heure_chr, 1, 2)) + as.numeric(substr(heure_chr, 4, 5)) / 60,
    day_period   = day_number + heure_num / 24,
    day_formated = format.day(jour),
    ## toujours 1 décimale (9,0 M et non 9 M), virgule française
    hauteur_label = paste0(sub(".", ",", sprintf("%.1f", hauteur), fixed = TRUE), " M"),
    label_pic = case_when(
      maree == "haute" ~ paste0(heure, "\n", hauteur_label),
      maree == "basse" ~ paste0(hauteur_label, "\n", heure)
    ),
    position_label_pic = case_when(
      maree == "haute" ~ hauteur + 3,
      maree == "basse" ~ hauteur - 3
    )
  ) %>%
  group_by(year, month) %>%
  mutate(hauteur_mean = mean(hauteur)) %>% ungroup() %>%
  group_by(year, jour) %>%
  mutate(hauteur_max = max(hauteur), n_value = n()) %>% ungroup() %>%
  arrange(year, month, day_period) %>%
  mutate(
    position_label_day = hauteur_max + 6,
    label_day = paste0(day_formated, "\n", strrep(".", n_value * 4))
  ) %>%
  ## Cycles : on trie chronologiquement puis on groupe les lignes 2 par 2
  ## (haute + basse). Suppose que les marées alternent sans trou (contrôlé en 02).
  mutate(
    date_time = as.POSIXct(paste(jour, heure), format = "%Y-%m-%d %H:%M", tz = "Europe/Paris")
  ) %>%
  arrange(annee, date_time, day_period) %>%
  mutate(cycle_id = rep(1:ceiling(nrow(.) / 2), each = 2)[1:nrow(.)]) %>%
  group_by(cycle_id) %>%
  mutate(
    within_id   = row_number(),
    ## coefficient manquant -> celui de l'autre marée du cycle
    coefficient = if_else(!is.na(coefficient), coefficient, mean(coefficient, na.rm = TRUE))
  ) %>%
  ungroup()

## Phases de lune (pleine lune, nouvelle lune, quartiers) rattachées au jour
moon <- read.csv(f_lunes, stringsAsFactors = FALSE) %>%
  mutate(jour = as.Date(jour, tz = "Europe/Paris"))

marees <- marees %>%
  left_join(moon %>% select(type, jour), by = "jour") %>%
  mutate(type = as.character(type))

rio::export(marees, f_marees_fmt)
message("Écrit : ", f_marees_fmt)
