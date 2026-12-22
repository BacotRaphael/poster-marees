## =============================================================================
## 00_config.R : chemins communs à tous les scripts du projet
## =============================================================================
## Chaque script commence par :
##     if (rstudioapi::isAvailable()) setwd(dirname(rstudioapi::getActiveDocumentContext()$path))
##     source("00_config.R")
## Il faut donc que le dossier de travail soit `scripts/` (automatique sous
## RStudio ; avec Rscript, lancer la commande depuis `scripts/`).
## Tous les chemins sont relatifs au dossier du projet : le dossier peut être
## déplacé ou cloné n'importe où.

racine <- normalizePath("..", winslash = "/")

dir_input        <- file.path(racine, "data/input")         # données sources, jamais modifiées par les scripts
dir_intermediate <- file.path(racine, "data/intermediate")  # produits intermédiaires (re-générables)
dir_output       <- file.path(racine, "data/output")        # tables finales lues par le graphique
dir_affiche      <- file.path(racine, "output")             # PDF final de l'affiche

for (d in c(dir_intermediate, dir_output, dir_affiche)) dir.create(d, showWarnings = FALSE, recursive = TRUE)

## Fichiers clés (un seul endroit où les nommer)
f_cabaigne_pdf <- file.path(dir_input,        "cabaigne_27.pdf")                   # entrée : PDF cabaigne.net (toute l'année 2027)
f_bretteville  <- file.path(dir_intermediate, "bretteville_cabaigne_2027.csv")     # sortie de 01 : marées Bretteville
f_lunes        <- file.path(dir_intermediate, "lunes_cabaigne_2027.csv")           # sortie de 01 : phases de lune
f_marees       <- file.path(dir_output,       "marees_bretteville_sur_ay.xlsx")    # sortie de 02, entrée de 03
f_marees_fmt   <- file.path(dir_output,       "marees_bretteville_sur_ay_formatted.xlsx")  # sortie de 03, entrée de 04
f_affiche_pdf  <- file.path(dir_affiche,      "horaire_marees_final_2027.pdf")     # sortie de 04
f_affiche_png  <- file.path(dir_affiche,      "horaire_marees_final_2027.png")     # sortie de 04
