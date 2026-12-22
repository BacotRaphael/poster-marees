## =============================================================================
## 02_assembler_marees.R : contrôle et assemblage de la table des marées 2027
## =============================================================================
## ENTRÉE   data/intermediate/bretteville_cabaigne_2027.csv   (sortie de 01)
## SORTIE   data/output/marees_bretteville_sur_ay.xlsx
##            annee, jour, heure, maree, hauteur, coefficient, source
##
## Ce script ne calcule rien : les données de Bretteville-sur-Ay (cabaigne.net)
## couvrent déjà toute l'année. Il ajoute `annee` et VÉRIFIE que la table est
## saine avant de la passer au formatage ; si un contrôle échoue, on s'arrête.
##
## Coefficient : donné par cabaigne pour les PLEINES mers uniquement (valeur
## nationale calculée comme le SHOM). Chaque BASSE mer reçoit ici celui de la
## pleine mer de la MÊME DEMI-JOURNÉE (matin avec matin, soir avec soir). C'est
## ce choix qui détermine le chiffre des ronds de l'affiche, posés sur les basses
## mers : il reproduit celui de la première version imprimée (qui venait des
## « lignes » matin/soir des pages Granville).

library(dplyr)
library(openxlsx)

if (rstudioapi::isAvailable()) setwd(dirname(rstudioapi::getActiveDocumentContext()$path))
source("00_config.R")

marees <- read.csv(f_bretteville, stringsAsFactors = FALSE) %>%
  mutate(
    jour        = as.Date(jour),
    heure       = as.character(heure),
    hauteur     = as.numeric(hauteur),
    coefficient = as.numeric(coefficient),
    annee       = as.integer(format(jour, "%Y")),
    source      = "cabaigne"
  ) %>%
  select(annee, jour, heure, maree, hauteur, coefficient, source) %>%
  arrange(jour, heure)

## --- coefficient des basses mers : celui de la pleine mer de la même demi-journée ---
## 1re basse mer du jour <-> 1re pleine mer du jour (« matin »), 2e <-> 2e (« soir »).
## S'il y a plus de basses que de pleines mers ce jour-là, on prend la dernière pleine mer.
marees <- marees %>%
  group_by(jour) %>%
  mutate(
    rang_maree  = ave(seq_along(maree), maree, FUN = seq_along),
    coef_hautes = list(coefficient[maree == "haute"]),
    coefficient = ifelse(
      maree == "basse",
      sapply(seq_along(maree), function(i) {
        h <- coef_hautes[[1]]
        if (length(h) == 0) NA_real_ else h[min(rang_maree[i], length(h))]
      }),
      coefficient
    )
  ) %>%
  ungroup() %>%
  select(-rang_maree, -coef_hautes)

## --- contrôles ---------------------------------------------------------------
dt <- as.POSIXct(paste(marees$jour, marees$heure), format = "%Y-%m-%d %H:%M", tz = "UTC")
ecart_h <- as.numeric(diff(dt), units = "hours")

stopifnot(
  "Il manque des jours : on attend 365 jours en 2027" =
    n_distinct(marees$jour) == 365 && min(marees$jour) == as.Date("2027-01-01") && max(marees$jour) == as.Date("2027-12-31"),
  "Heures illisibles"                            = !anyNA(dt),
  "Marées en double"                             = !anyDuplicated(dt),
  "Une haute et une basse doivent alterner"      = all(marees$maree[-1] != marees$maree[-nrow(marees)]),
  "Intervalle entre marées hors de 4 h - 9 h"    = all(ecart_h > 4 & ecart_h < 9),
  "Hauteur manquante"                            = !anyNA(marees$hauteur),
  "Il manque un coefficient"                     = !anyNA(marees$coefficient)
)

message(sprintf("OK : %d marées, du %s au %s ; hauteurs %.2f - %.2f m ; coefficients %d - %d",
                nrow(marees), min(marees$jour), max(marees$jour),
                min(marees$hauteur), max(marees$hauteur),
                min(marees$coefficient, na.rm = TRUE), max(marees$coefficient, na.rm = TRUE)))

write.xlsx(marees, f_marees)
message("Écrit : ", f_marees)
