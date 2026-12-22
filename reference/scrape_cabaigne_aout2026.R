## ---------------------------------------------------------------
## Scraping des horaires de marées - Bretteville-sur-Ay (cabaigne.net)
## ---------------------------------------------------------------
# require(pacman)
# p_load(zoo)

# install.packages(c("rvest", "dplyr", "stringr", "openxlsx", "stringi", "purrr", "zoo", "httr"))
library(rvest)
library(dplyr)
library(stringr)
library(stringi)
library(openxlsx)
library(purrr)
library(zoo)
library(httr)

setwd("C:/Users/Rapha/Dropbox/R/marées bretteville/")

url <- "https://www.cabaigne.net/france/normandie/bretteville-sur-ay/horaire-marees/mois/all/"

# 1. Télécharger la page une seule fois
#    encoding = "UTF-8" est indispensable ici : la page est servie en UTF-8
#    mais read_html() la détecte parfois mal (surtout sous Windows), ce qui
#    corrompt les accents ("août" devient "aoÃ»t").
page <- read_html(url, encoding = "UTF-8")

# 2. Chaque jour est un <h3> (ex: "vendredi 14 août 2026") suivi
#    immédiatement d'un <table> qui contient les 3-4 marées du jour.
#    On récupère les deux listes en parallèle, dans l'ordre du DOM.
day_headers <- page %>% html_elements("h3")
day_tables  <- page %>% html_elements("h3 + table")

# Vérification : il doit y avoir autant d'en-têtes que de tables
stopifnot(length(day_headers) == length(day_tables))

# 3. Dictionnaire mois -> numéro, EN ASCII SANS ACCENTS.
#    On translittère le texte scrapé (stri_trans_general) avant de le
#    comparer : ça évite tout problème d'encodage UTF-8 / Windows (cp1252)
#    entre le fichier .R et le texte lu sur la page.
mois_fr <- c(
  "janvier" = 1, "fevrier" = 2, "mars" = 3, "avril" = 4,
  "mai" = 5, "juin" = 6, "juillet" = 7, "aout" = 8,
  "septembre" = 9, "octobre" = 10, "novembre" = 11, "decembre" = 12
)

# 4. Fonction qui transforme UN en-tête de jour ("vendredi 14 août 2026")
#    en une vraie Date R
parse_date_fr <- function(txt) {
  txt_ascii <- txt %>% stri_trans_general("Latin-ASCII") %>% str_to_lower()
  parts <- str_match(txt_ascii, "(\\d{1,2})\\s+(\\S+)\\s+(\\d{4})")
  jour  <- as.integer(parts[, 2])
  mois  <- mois_fr[parts[, 3]]
  annee <- as.integer(parts[, 4])

  if (is.na(mois)) {
    stop("Mois non reconnu dans l'en-tete : '", txt, "' (nettoye : '", txt_ascii, "')")
  }

  as.Date(sprintf("%04d-%02d-%02d", annee, mois, jour))
}

# 5. Pour chaque jour, extraire son tableau de marées et l'associer à la date
one_day <- function(header_node, table_node) {
  date_jour <- parse_date_fr(html_text2(header_node))

  tbl <- table_node %>%
    html_table(header = TRUE) %>%
    rename(maree = 1, heure = 2, hauteur = 3) %>%
    mutate(
      annee   = as.integer(format(date_jour, "%Y")),
      jour    = date_jour,
      heure   = heure,
      maree   = if_else(str_detect(maree, "haute"), "haute", "basse"),
      hauteur = as.numeric(str_remove(hauteur, "m$"))
    ) %>%
    select(annee, jour, heure, maree, hauteur)

  tbl
}

# 6. Boucle sur tous les jours (Map applique one_day() en gardant l'ordre)
marees <- Map(one_day, day_headers, day_tables) %>%
  bind_rows()

# Aperçu
head(marees)
nrow(marees)

## Controle qualite : deux marees CONSECUTIVES du meme type (ex: haute
## puis haute, sans basse entre les deux) signalent un extremum manquant
## dans les donnees SOURCE de cabaigne.net (verifie manuellement pour le
## 3-4 fevrier 2027 : confirme present sur le site lui-meme, pas un bug
## du scraper). On les repere ici pour connaitre l'ampleur du phenomene.
marees %>%
  arrange(jour, heure) %>%
  mutate(maree_precedente = lag(maree)) %>%
  filter(maree == maree_precedente) %>%
  select(jour, heure, maree)

## ---------------------------------------------------------------
## 7. Coefficient de marée
## ---------------------------------------------------------------
## Le coefficient (échelle 20-120) est une valeur NATIONALE, calculée par
## le SHOM pour Brest mais valable pour tous les ports de Dunkerque à
## Saint-Jean-de-Luz (source : lexique maree.info). cabaigne.net ne
## l'affiche pas pour Bretteville-sur-Ay, mais on peut aller le chercher
## sur maree.info (port de Brest, id 82) puis l'associer à nos marées
## par date.
##
## La page /82/coefficients?d=AAAAMM01 est un calendrier mensuel qui,
## contrairement aux pages "horaires" de maree.info, se charge très bien
## en HTTP simple (pas besoin de JS) : chaque jour y est une ligne <tr>
## avec un <td class="Event" id="D20260814"> (la date) suivi d'1 ou 2
## <td class="Coef"> (coefficient du matin / du soir).

# 7a. Récupère le calendrier des coefficients Brest pour UN mois donné
#     read_html() envoie un User-Agent par defaut (type "libcurl") que
#     maree.info semble bloquer / servir differemment (anti-bot). On
#     passe donc par httr::GET avec un vrai User-Agent de navigateur.
one_month_coef <- function(annee, mois) {
  url <- sprintf("https://www.maree.info/82/coefficients?d=%04d%02d01", annee, mois)

  resp <- GET(
    url,
    user_agent("Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36")
  )

  if (status_code(resp) != 200) {
    stop(sprintf("Requete echouee pour %04d-%02d : code HTTP %s", annee, mois, status_code(resp)))
  }

  page_coef <- read_html(content(resp, as = "text", encoding = "UTF-8"))
  rows <- page_coef %>% html_elements("table.CalendrierMois tr")

  if (length(rows) == 0) {
    txt <- content(resp, as = "text", encoding = "UTF-8")
    warning(sprintf(
      "Aucune ligne trouvee pour %04d-%02d. Debut de la reponse : %s",
      annee, mois, substr(txt, 1, 300)
    ))
  }

  map_dfr(rows, function(r) {
    ev <- html_element(r, "td.Event")
    if (is.na(ev)) return(NULL)  # ligne d'en-tête du mois, on l'ignore

    date_id  <- html_attr(ev, "id")                      # ex: "D20260814"
    date_jour <- as.Date(str_remove(date_id, "^D"), format = "%Y%m%d")

    coefs <- r %>% html_elements("td.Coef") %>% html_text2() %>% as.numeric()

    tibble(jour = date_jour, rang = seq_along(coefs), coefficient = coefs)
  })
}

# 7b. Boucle sur tous les mois couverts par nos données de marées
mois_a_recuperer <- seq(
  from = as.Date(format(min(marees$jour), "%Y-%m-01")),
  to   = as.Date(format(max(marees$jour), "%Y-%m-01")),
  by   = "month"
)

coef_brest <- map_dfr(mois_a_recuperer, function(d) {
  Sys.sleep(0.5)  # politesse envers le serveur
  one_month_coef(as.integer(format(d, "%Y")), as.integer(format(d, "%m")))
})

stopifnot("coef_brest est vide, la page ne s'est pas parsee comme prevu" = nrow(coef_brest) > 0)

# 7c. On associe chaque MARÉE HAUTE à son coefficient, en appariant par
#     jour + "rang" (1ere ou 2eme marée haute du jour), puisque le
#     calendrier Brest ne donne pas d'heure précise, seulement un ordre.
marees <- marees %>%
  mutate(datetime = as.POSIXct(paste(jour, heure), format = "%Y-%m-%d %H:%M", tz = "Europe/Paris")) %>%
  arrange(datetime)

haute_coef <- marees %>%
  filter(maree == "haute") %>%
  group_by(jour) %>%
  mutate(rang = row_number()) %>%
  ungroup() %>%
  left_join(coef_brest, by = c("jour", "rang")) %>%
  select(datetime, coefficient)

marees <- marees %>%
  left_join(haute_coef, by = "datetime")

# 7d. Les MARÉES BASSES n'ont pas de coefficient propre : par convention on
#     leur attribue celui de la pleine mer la plus proche dans le temps.
marees <- marees %>%
  arrange(datetime) %>%
  mutate(
    haute_time = if_else(!is.na(coefficient), datetime, as.POSIXct(NA)),
    time_prev  = na.locf(haute_time, na.rm = FALSE),
    time_next  = na.locf(haute_time, na.rm = FALSE, fromLast = TRUE),
    coef_prev  = na.locf(coefficient, na.rm = FALSE),
    coef_next  = na.locf(coefficient, na.rm = FALSE, fromLast = TRUE),
    coefficient = case_when(
      is.na(coef_prev) ~ coef_next,
      is.na(coef_next) ~ coef_prev,
      abs(as.numeric(datetime - time_prev)) <= abs(as.numeric(time_next - datetime)) ~ coef_prev,
      TRUE ~ coef_next
    )
  ) %>%
  select(annee, jour, heure, maree, hauteur, coefficient)

# Aperçu
head(marees, 10)
sum(is.na(marees$coefficient))  # doit être 0 (ou très proche de 0)

# 8. Export en xlsx
write.xlsx(marees, "data/marees_bretteville_sur_ay_old.xlsx")

# (Alternative JSON si tu préfères)
# jsonlite::write_json(marees, "data/marees_bretteville_sur_ay_old.json", dataframe = "rows")
