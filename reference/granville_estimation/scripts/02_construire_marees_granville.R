## =============================================================================
## 02_construire_marees.R : table complète des marées 2027 (Bretteville-sur-Ay)
## =============================================================================
## BUT
##   Produire une ligne par marée (haute / basse) pour TOUTE l'année 2027, avec
##   heure, hauteur et coefficient, pour le port de Bretteville-sur-Ay.
##
## POURQUOI CE SCRIPT
##   * Les heures/hauteurs de Bretteville (cabaigne.net) ne vont que jusqu'au
##     23/09/2027 (le site ne publie qu'une fenêtre glissante d'environ 13 mois)
##     et n'ont PAS de coefficient.
##   * Granville (meteoconsult.fr + PDF SHOM de décembre) couvre toute l'année et
##     donne un coefficient pour chaque marée. Le coefficient est une valeur
##     nationale, valable à Bretteville comme à Granville.
##   => La table de base est celle de GRANVILLE ; on y plaque les valeurs
##      réelles de Bretteville quand elles existent, et on estime le reste.
##
## ENTRÉES
##   data/input/bretteville_cabaigne_2027.xlsx            heures/hauteurs réelles Bretteville
##   data/input/granville_meteoconsult_html/<mois>-2027.htm   pages enregistrées à la main
##   data/intermediate/granville_pdf_2027-12.csv          décembre, issu du PDF (étape 01)
## SORTIES
##   data/intermediate/coefficients_granville_2027.xlsx   toutes les marées Granville + coef
##   data/output/marees_bretteville_sur_ay.xlsx           table finale (colonne `source`)
##
## COLONNE `source` DE LA SORTIE
##   bretteville       valeur réelle (cabaigne.net)
##   estime_granville  heure = Granville + décalage médian ; hauteur = régression
##                     sur les marées communes (erreur typique ~0,2 m / ~20 min)
##   interpole         jour absent des sources Granville (6 déc. 2027, erreur du PDF)
##
## NOTE TECHNIQUE
##   Les heures sont traitées en UTC = simple « heure légale affichée » : évite les
##   NA dus aux heures inexistantes lors du passage à l'heure d'été.

library(rvest)
library(dplyr)
library(stringr)
library(purrr)
library(openxlsx)

if (rstudioapi::isAvailable()) setwd(dirname(rstudioapi::getActiveDocumentContext()$path))
source("00_config.R")

dir_html <- file.path(dir_input, "granville_meteoconsult_html")

mois_fr_url <- c(
  "01" = "janvier",   "02" = "fevrier",  "03" = "mars",     "04" = "avril",
  "05" = "mai",       "06" = "juin",     "07" = "juillet",  "08" = "aout",
  "09" = "septembre", "10" = "octobre",  "11" = "novembre", "12" = "decembre"
)


## -----------------------------------------------------------------------------
## 1. Marées réelles de Bretteville-sur-Ay
## -----------------------------------------------------------------------------
marees <- read.xlsx(f_bretteville, detectDates = TRUE) %>%
  mutate(jour = as.Date(jour), heure = as.character(heure)) %>%
  filter(jour >= as.Date("2027-01-01"), jour <= as.Date("2027-12-31"))

message(sprintf("Bretteville (réel) : %d marées du %s au %s",
                nrow(marees), min(marees$jour), max(marees$jour)))


## -----------------------------------------------------------------------------
## 2. Marées de Granville
## -----------------------------------------------------------------------------
## 2a. Lecture d'UNE page mensuelle meteoconsult enregistrée depuis le navigateur.
##     (Le site renvoie 403 aux scripts : les pages sont donc enregistrées à la
##     main, voir README.) Le mois et l'année sont lus dans le NOM du fichier,
##     ex. "janvier-2027.htm".
##
##     Structure HTML : chaque jour est un <div class="tide"> contenant 1 ou 2
##     <div class="tide-line"> (matin / soir), chacun avec un .high-tide, un
##     .low-tide (l'un des deux peut manquer près de minuit) et un coefficient
##     .coef partagé par la paire.
one_month_granville <- function(fichier) {
  nom <- basename(fichier) %>%
    str_to_lower() %>%
    str_replace_all(c("é" = "e", "è" = "e", "û" = "u"))
  m <- str_match(nom, "([a-z]+)[ -](\\d{4})")
  mois  <- as.integer(names(mois_fr_url)[match(m[, 2], mois_fr_url)])
  annee <- as.integer(m[, 3])
  if (is.na(mois) || is.na(annee)) {
    stop(sprintf("Nom de fichier non reconnu : '%s' (attendu : un nom de mois suivi de l'année, ex. 'janvier-2027.htm')",
                 basename(fichier)))
  }
  slug <- sprintf("%s-%04d", mois_fr_url[[sprintf("%02d", mois)]], annee)

  page     <- read_html(fichier, encoding = "UTF-8")
  day_divs <- page %>% html_elements("div.tide")
  if (length(day_divs) == 0) {
    warning(sprintf("Aucun jour trouvé pour %s : structure de la page changée ?", slug))
  }

  map_dfr(day_divs, function(d) {
    ## La div de date porte la classe "tide-date week" en semaine mais
    ## "tide-date weekEnd" le week-end : on ne filtre que sur ".tide-date".
    day_num <- d %>%
      html_element(".tide-date span") %>%
      html_text2() %>%
      str_extract("\\d+") %>%
      as.integer()
    if (is.na(day_num)) {
      stop("Impossible d'extraire le numéro du jour pour un <div class=\"tide\"> : structure HTML inattendue")
    }
    date_jour <- as.Date(sprintf("%04d-%02d-%02d", annee, mois, day_num))

    map_dfr(d %>% html_elements(".tide-container .tide-line"), function(l) {
      coef <- l %>% html_element(".coef span") %>% html_text2() %>% as.numeric()
      res  <- list()

      ht <- html_element(l, ".high-tide")
      if (!is.na(ht)) {
        res$haute <- tibble(
          jour        = date_jour,
          heure       = html_element(ht, ".hour")   %>% html_text2(),
          maree       = "haute",
          hauteur_gv  = html_element(ht, ".height") %>% html_text2() %>% str_remove("m$") %>% as.numeric(),
          coefficient = coef
        )
      }
      lt <- html_element(l, ".low-tide")
      if (!is.na(lt)) {
        res$basse <- tibble(
          jour        = date_jour,
          heure       = html_element(lt, ".hour")   %>% html_text2(),
          maree       = "basse",
          hauteur_gv  = html_element(lt, ".height") %>% html_text2() %>% str_remove("m$") %>% as.numeric(),
          coefficient = coef
        )
      }
      bind_rows(res)
    })
  })
}

## 2b. Lecture de tous les mois : pages HTML + CSV(s) issus de PDF
fichiers_html <- list.files(dir_html, pattern = "\\.html?$", full.names = TRUE)
fichiers_csv  <- list.files(dir_intermediate, pattern = "^granville_pdf_.*\\.csv$", full.names = TRUE)
stopifnot("Aucune page .htm dans data/input/granville_meteoconsult_html/" = length(fichiers_html) > 0)

liste_html <- map(fichiers_html, function(f) {
  res <- one_month_granville(f)
  message("OK ", basename(f), " (", nrow(res), " marées)")
  res
})
liste_csv <- map(fichiers_csv, function(f) {
  res <- read.csv(f, stringsAsFactors = FALSE) %>%
    mutate(jour = as.Date(jour), heure = as.character(heure),
           hauteur_gv = as.numeric(hauteur_gv), coefficient = as.numeric(coefficient)) %>%
    as_tibble()
  message("OK ", basename(f), " (", nrow(res), " marées, source PDF)")
  res
})

## distinct() élimine les doublons éventuels (même mois enregistré deux fois)
coef_granville <- bind_rows(c(liste_html, liste_csv)) %>% distinct()
stopifnot("coef_granville est vide : les pages ne se sont pas parsées comme prévu" = nrow(coef_granville) > 0)
message(sprintf("Granville : %d mois lus, du %s au %s",
                length(liste_html) + length(liste_csv),
                min(coef_granville$jour), max(coef_granville$jour)))

## 2c. Horodatage. meteoconsult affiche "09h24" (avec un h), les CSV "09:24".
coef_granville <- coef_granville %>%
  mutate(
    heure_std   = str_replace(heure, "h", ":"),
    datetime_gv = as.POSIXct(paste(jour, heure_std), format = "%Y-%m-%d %H:%M", tz = "UTC")
  ) %>%
  arrange(datetime_gv)
stopifnot("datetime_gv contient des NA : format d'heure non reconnu" = !anyNA(coef_granville$datetime_gv))

## Export intermédiaire (utile pour contrôler les coefficients à l'œil)
coef_granville %>%
  select(jour, heure = heure_std, maree, hauteur_gv, coefficient) %>%
  write.xlsx(file.path(dir_intermediate, "coefficients_granville_2027.xlsx"))


## -----------------------------------------------------------------------------
## 3. Table de base = toutes les marées de Granville en 2027
## -----------------------------------------------------------------------------
base <- coef_granville %>%
  filter(jour >= as.Date("2027-01-01"), jour <= as.Date("2027-12-31")) %>%
  transmute(datetime = datetime_gv, maree, hauteur_gv, coefficient, source = "granville")

## 3a. Jours absents des sources Granville (ex. 6 déc. 2027) : interpolation
##     linéaire de l'heure, de la hauteur et du coefficient entre la dernière
##     marée avant le trou et la première après, séparément pour chaque type.
##     Une période de marée dure ~12h25 : un écart > 18 h = marées manquantes.
combler_trous <- function(df) {
  ajouts <- map_dfr(c("haute", "basse"), function(typ) {
    d   <- df %>% filter(maree == typ) %>% arrange(datetime)
    pas <- as.numeric(diff(d$datetime), units = "hours")
    map_dfr(which(pas > 18), function(i) {
      n_manq <- round(pas[i] / 12.42) - 1
      if (n_manq < 1) return(NULL)
      k  <- seq_len(n_manq) / (n_manq + 1)
      t0 <- as.numeric(d$datetime[i]); t1 <- as.numeric(d$datetime[i + 1])
      tibble(
        datetime    = as.POSIXct(t0 + k * (t1 - t0), origin = "1970-01-01", tz = "UTC"),
        maree       = typ,
        hauteur_gv  = d$hauteur_gv[i] + k * (d$hauteur_gv[i + 1] - d$hauteur_gv[i]),
        coefficient = round(d$coefficient[i] + k * (d$coefficient[i + 1] - d$coefficient[i])),
        source      = "interpole"
      )
    })
  })
  bind_rows(df, ajouts) %>% arrange(datetime)
}
base <- combler_trous(base)
message(sprintf("%d marées interpolées (jours manquants dans les sources Granville)",
                sum(base$source == "interpole")))

## 3b. Coefficients isolés manquants (une marée seule sur sa ligne de la page web,
##     sans coefficient) : on reprend celui de la marée précédente (même cycle),
##     ou à défaut de la suivante.
for (i in seq_len(nrow(base))) {
  if (is.na(base$coefficient[i]) && i > 1) base$coefficient[i] <- base$coefficient[i - 1]
}
for (i in rev(seq_len(nrow(base)))) {
  if (is.na(base$coefficient[i]) && i < nrow(base)) base$coefficient[i] <- base$coefficient[i + 1]
}


## -----------------------------------------------------------------------------
## 4. Heures et hauteurs de Bretteville
## -----------------------------------------------------------------------------
## - Marée Granville appariée à une marée Bretteville du même type à moins de 2 h
##   -> on prend les valeurs RÉELLES de Bretteville.
## - Sinon (fin 2027, ou marée absente de cabaigne.net) -> estimation depuis
##   Granville : régression linéaire hauteur_bretteville ~ hauteur_granville (par
##   type de marée, ajustée sur les marées appariées) et décalage horaire médian
##   Bretteville - Granville.
marees <- marees %>%
  mutate(datetime = as.POSIXct(paste(jour, heure), format = "%Y-%m-%d %H:%M", tz = "UTC"))

base$idx_br <- vapply(seq_len(nrow(base)), function(i) {
  cand <- which(marees$maree == base$maree[i])
  if (length(cand) == 0) return(NA_integer_)
  ecarts <- abs(as.numeric(marees$datetime[cand]) - as.numeric(base$datetime[i]))
  if (min(ecarts) <= 2 * 3600) cand[which.min(ecarts)] else NA_integer_
}, integer(1))

appar <- base %>%
  filter(!is.na(idx_br)) %>%
  mutate(hauteur_br = marees$hauteur[idx_br],
         decal_s    = as.numeric(marees$datetime[idx_br]) - as.numeric(datetime))
stopifnot("Pas assez de marées Bretteville appariées pour calibrer l'estimation" = nrow(appar) > 100)

modeles    <- split(appar, appar$maree) %>% map(~ lm(hauteur_br ~ hauteur_gv, data = .x))
decalage_s <- median(appar$decal_s)
message(sprintf("Calibration sur %d marées : décalage horaire médian %.0f min ; résidu sd haute/basse = %.2f / %.2f m",
                nrow(appar), decalage_s / 60, sigma(modeles$haute), sigma(modeles$basse)))

base$hauteur_est <- NA_real_
for (typ in c("haute", "basse")) {
  ii <- base$maree == typ
  base$hauteur_est[ii] <- predict(modeles[[typ]], newdata = data.frame(hauteur_gv = base$hauteur_gv[ii]))
}

reel     <- !is.na(base$idx_br)
dt_final <- ifelse(reel,
                   as.numeric(marees$datetime[base$idx_br]),
                   round((as.numeric(base$datetime) + decalage_s) / 60) * 60)
dt_final <- as.POSIXct(dt_final, origin = "1970-01-01", tz = "UTC")

resultat <- tibble(
  annee       = as.integer(format(dt_final, "%Y")),
  jour        = as.Date(format(dt_final, "%Y-%m-%d")),
  heure       = format(dt_final, "%H:%M"),
  maree       = base$maree,
  hauteur     = round(ifelse(reel, marees$hauteur[base$idx_br], base$hauteur_est), 2),
  coefficient = base$coefficient,
  source      = case_when(reel ~ "bretteville",
                          base$source == "interpole" ~ "interpole",
                          TRUE ~ "estime_granville")
) %>% arrange(jour, heure)

message("Répartition des sources :")
print(table(resultat$source))
message(sprintf("Période couverte : %s -> %s ; %d marées sans coefficient",
                min(resultat$jour), max(resultat$jour), sum(is.na(resultat$coefficient))))


## -----------------------------------------------------------------------------
## 5. Export
## -----------------------------------------------------------------------------
write.xlsx(resultat, f_marees)
message("Écrit : ", f_marees)
