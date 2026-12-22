## =============================================================================
## 04_graphique_affiche.R : l'affiche « Horaires de la cuisson du pain - 2027 »
## =============================================================================
## ENTRÉE   data/output/marees_bretteville_sur_ay_formatted.xlsx  (sortie de 03)
## SORTIE   output/horaire_marees_final_2027.pdf   (14 x 20 pouces)
##
## PRINCIPE
##   Un panneau par mois (facet_wrap2, 1 colonne). Dans chaque panneau :
##     - la courbe lissée (spline) passant par toutes les marées du mois ;
##     - au-dessus : jour + heure/hauteur de chaque pleine mer ;
##     - au milieu : un rond par cycle avec le coefficient (jaune si >= 100) ;
##     - en dessous : hauteur/heure de chaque basse mer ;
##     - un petit rond noir = pleine lune, rond blanc = nouvelle lune.
##   Le fond est un dégradé en 3 bandes bleues (janv-avr / mai-août / sept-déc).
##
## ATTENTION : RÉGLAGES MANUELS INTERDÉPENDANTS
##   Les frontières entre bandes de couleur (`breaks`, plus bas) sont exprimées en
##   fraction de la hauteur de la page, comptée depuis le bas. Elles ont été
##   calées À LA MAIN pour tomber entre deux mois. Toute modification de
##   panel.spacing.y, plot.margin, du caption, des tailles de texte ou du
##   format du PDF décale les mois par rapport aux bandes : il faut alors
##   re-régler `breaks` (et `mois_fonce` si une frontière change de mois).
##
## POUR VISUALISER CORRECTEMENT DANS RSTUDIO (dégradé) : Tools > Global Options >
##   General > Graphics > Backend = AGG ou Cairo (pas « Windows »).
##   Les polices viennent de Google Fonts : connexion internet nécessaire.

library(tidyverse)   # ggplot2, dplyr, purrr...
library(rio)         # import()
library(ggh4x)       # facet_wrap2, strip_themed
library(ggtext)      # element_textbox_simple (titre, sous-titre)
library(sysfonts)    # font_add_google
library(showtext)    # showtext_auto
library(patchwork)   # marge blanche autour de l'affiche

if (rstudioapi::isAvailable()) setwd(dirname(rstudioapi::getActiveDocumentContext()$path))
source("00_config.R")

font_add_google("Roboto")
font_add_google("Montserrat")
showtext_auto()


## -----------------------------------------------------------------------------
## 1. Données
## -----------------------------------------------------------------------------
marees <- import(f_marees_fmt, guess_max = 2000)

## Courbe lissée par mois : spline passant par toutes les marées (hautes et basses)
## du mois, évaluée en 2000 points.
mois_presents <- marees %>% filter(year == 2027) %>% distinct(month)
spline_mois <- function(y = 2027, m = 1) {
  d <- marees %>% filter(year == y, month == m)
  data.frame(spline(d$day_period, d$hauteur, n = 2000)) %>%
    rename(day_period = x, hauteur = y) %>%
    mutate(month = m)
}
df.smooth <- map_dfr(mois_presents$month, \(m) spline_mois(m = m))


## -----------------------------------------------------------------------------
## 2. Réglages visuels
## -----------------------------------------------------------------------------
## Couleurs
col_black        <- "grey25"
col_grey         <- "grey35"
col_title        <- col_black      # titre et sous-titre
col_axis         <- col_black      # titres de mois, libellés MARÉE HAUTE/BASSE, caption
col_day          <- col_black      # initiale + n° du jour
color_text       <- col_grey       # heure/hauteur des marées
color_line       <- col_black      # courbe
col_accent_maree <- "#F9C74F"      # rond de coefficient >= 100 (vives-eaux)

## Texte heure/hauteur plus clair sur les bandes bleu foncé (sept -> déc)
mois_fonce     <- 9                # 1er mois sur fond foncé (= 3e bande)
col_text_fonce <- "grey80"         # les noms de jours restent en col_day

## Polices
font_title <- "Montserrat"
font_all   <- "Roboto"

## Fond : 3 bandes bleues en dégradé "dur" (chaque couleur est répétée deux fois
## pour créer une frontière nette). Palette du bas vers le haut de la page.
pal_ocean <- c("#0077b6", "#00b4d8", "#90e0ef")        # foncé (sept-déc), moyen (mai-août), clair (janv-avr)
breaks    <- c(0, .308, .595, 1)                       # frontières, en fraction de hauteur depuis le BAS : À RE-CALER À LA MAIN
stops     <- c(rbind(breaks[-length(breaks)], breaks[-1]))
cols      <- rep(pal_ocean, each = 2)
fond_bandes <- grid::linearGradient(
  colours = cols, stops = stops,
  x1 = 0, y1 = 0, x2 = 0, y2 = 1
)

## Titres de mois, en français sans dépendre de la locale (\u = caractères accentués)
noms_mois <- c("JANVIER", "FÉVRIER", "MARS", "AVRIL", "MAI", "JUIN", "JUILLET",
               "AOÛT", "SEPTEMBRE", "OCTOBRE", "NOVEMBRE", "DÉCEMBRE")

## Position horizontale de chaque titre de mois (en escalier, janvier le plus à
## droite). Valeurs calées à la main, une par mois.
hjust_titres_mois <- c(.57, .52, .53, .49, .46, .46, .44, .37, .29, .25, .21, .18)

caption_affiche <- "Inspiré du « Calendrier des marées » (affiche rayée ou unie) de Les-marées.com  ·  R. Bacot"


## -----------------------------------------------------------------------------
## 3. Graphique
## -----------------------------------------------------------------------------
plot.maree <- marees %>%
  filter(year == 2027) %>%
  ggplot(aes(x = day_period, y = hauteur)) +

  ## courbe lissée
  geom_line(data = df.smooth, color = color_line, linewidth = .7) +

  ## un panneau par mois
  facet_wrap2(
    vars(month), ncol = 1,
    strip = strip_themed(text_x = elem_list_text(hjust = hjust_titres_mois)),
    labeller = as_labeller(\(x) noms_mois[as.integer(x)])
  ) +

  ## heure + hauteur à chaque pic (couleur calculée ici : plus claire à partir de mois_fonce)
  geom_text(
    aes(y = position_label_pic, label = label_pic,
        color = if_else(month >= mois_fonce, col_text_fonce, color_text)),
    size = rel(1.4), lineheight = 1, show.legend = FALSE
  ) +

  ## jour (« V 1 ») + un point par marée, au-dessus des labels de pic ; 1 ligne par jour
  geom_text(
    data = . %>% group_by(jour) %>% filter(row_number() == 1),
    aes(y = position_label_day, label = label_day),
    size = rel(2), lineheight = .4, hjust = 0, color = col_day, show.legend = FALSE
  ) +

  ## rond du coefficient : un par cycle (au niveau du 2e point), jaune si >= 100
  geom_point(
    data = . %>% group_by(year, month, day_number) %>% filter(within_id == 2),
    aes(y = 6.5, fill = coefficient >= 100, color = after_scale(fill)),
    shape = 21, size = 3.75
  ) +
  geom_text(
    data = . %>% group_by(year, month, day_number) %>% filter(within_id == 2),
    aes(y = 6.5, label = coefficient), size = rel(1.5), color = col_black, fontface = "bold"
  ) +

  ## phases de lune : pleine lune (rond noir) et nouvelle lune (rond blanc)
  geom_point(
    data = . %>% filter(within_id == 1, type == "Pleine lune") %>% group_by(jour) %>% filter(cycle_id == min(cycle_id)),
    aes(y = 6.5 + (5.5 - hauteur)), shape = 21, size = 2, position = position_nudge(x = -0.015),
    fill = col_black, color = col_black
  ) +
  geom_point(
    data = . %>% filter(within_id == 1, type == "Nouvelle lune") %>% group_by(jour) %>% filter(cycle_id == min(cycle_id)),
    aes(y = 6.5 + (5.5 - hauteur)), shape = 21, size = 2, position = position_nudge(x = -0.015),
    fill = "white", color = col_black
  ) +

  labs(
    title    = "Horaires de la cuisson du pain - 2027",
    subtitle = "VITE, ELLE DESCEND!!",
    x = NULL, y = NULL,
    caption  = caption_affiche
  ) +

  ## axes : pas de graduation en x ; en y, seulement deux libellés (basse / haute)
  scale_x_continuous(limits = c(1, NA), expand = expansion(mult = 0.01, add = 0.02), breaks = NULL) +
  scale_y_continuous(
    labels = c("-0.5" = toupper("marée\nbasse"), "13.5" = toupper("marée\nhaute")),
    expand = c(.02, .02), breaks = c(-0.5, 13.5)
  ) +
  scale_fill_manual(values = c("white", col_accent_maree), guide = "none") +
  scale_color_identity() +   # les couleurs sont déjà calculées dans aes()

  theme_minimal() +
  theme(
    text       = element_text(color = color_text, family = font_all),
    axis.text  = element_text(color = color_text),
    axis.text.y.left = element_text(margin = margin(l = 10, r = 10), angle = 90, hjust = .5, vjust = .5,
                                    size = rel(1.1), color = col_axis),
    strip.text = element_text(color = col_axis, size = rel(1.3), margin = margin(0, 0, -6.3, 0)),
    strip.placement = "outside",

    plot.title = element_textbox_simple(color = col_title, hjust = .5, halign = .5, family = font_title,
                                        face = "bold", size = rel(4), margin = margin(t = 15, b = 25)),
    plot.subtitle = element_textbox_simple(color = col_title, hjust = .5, halign = .5, family = font_title,
                                           face = "plain", size = rel(2.5), margin = margin(b = 20)),
    plot.title.position = "plot",

    ## Crédit en bas à droite, même gris et même police que les titres de mois.
    ## NB : margin(t = 20) descend le caption vers le cadre ; la marge basse de
    ## plot.margin (12.3) est réduite d'autant pour que la hauteur totale reste
    ## celle d'avant le caption (40 pt - ~7.7 pt de texte - 20 pt) : sinon les mois
    ## bougent par rapport aux bandes de couleur.
    plot.caption.position = "plot",
    plot.caption = element_text(color = col_axis, family = font_all, size = rel(.8), hjust = 1,
                                margin = margin(t = 20)),
    plot.margin  = margin(40, 30, 12.3, 20),

    plot.background  = element_rect(fill = fond_bandes, color = col_black, linewidth = 1.7),
    panel.background = element_rect(fill = NA, color = NA),   # laisse passer les bandes
    panel.grid.major = element_blank(),
    panel.grid.minor = element_blank(),
    panel.spacing.y  = unit(.0145, "npc")                     # espace entre deux mois (cf. ATTENTION en tête)
  ) +
  coord_cartesian(clip = "off")

plot.maree   # aperçu dans RStudio


## -----------------------------------------------------------------------------
## 4. Export PDF avec marge blanche autour de l'affiche
## -----------------------------------------------------------------------------
## L'affiche est entourée d'espaces vides (patchwork) pour obtenir une marge
## blanche de ~1/82 de la largeur (~4 mm). Fond blanc (pas de transparence)
## pour l'imprimeur.
layout <- plot_spacer() + plot_spacer() + plot_spacer() +
  plot_spacer() + plot.maree            + plot_spacer() +
  plot_spacer() + plot_spacer() + plot_spacer()

p_final <- layout + plot_layout(widths = c(1, 80, 1), heights = c(1, 80, 1))

## pdf 
ggsave(plot = p_final, filename = f_affiche_pdf,
       device = cairo_pdf, width = 14, height = 20, dpi = 300, bg = "white")
message("Écrit : ", f_affiche_pdf)

## png (device Cairo : respecte les bandes dures du fond, contrairement à ragg)
showtext_opts(dpi = 300)
ggsave(plot = p_final, filename = f_affiche_png,
       device = \(filename, width, height, ...)
         png(filename, width = width, height = height, units = "in", res = 300, type = "cairo"),
       width = 14, height = 20, dpi = 300, bg = "white")
showtext_opts(dpi = 96)
message("Écrit : ", f_affiche_png)

## -----------------------------------------------------------------------------
## Pistes d'amélioration (non faites)
## -----------------------------------------------------------------------------
## * Le début et la fin de chaque spline n'ont ni donnée avant ni après : la vague
##   semble plus grande qu'elle ne devrait. Il faudrait prédire avant/après pour
##   chaque mois (début et fin d'année) et emprunter aux mois voisins ailleurs.
## * Incliner les labels de pic selon la pente de la courbe (pente de la haute
##   à chaque x -> angle du geom_text).
## * Alternative aux bandes de fond calées à la main : mettre le texte de l'axe y,
##   le titre et le sous-titre DANS le panneau, ajouter des marges, et colorer
##   panel.background avec scale_fill_manual().
## * Ajouter une légende en pied de page (rond jaune = coefficient >= 100,
##   rond noir/blanc = pleine/nouvelle lune, heures légales, source des données).
## * Si on ajoute un mois ou un format de page : re-caler `breaks`,
##   `hjust_titres_mois` et panel.spacing.y pour garder les titres de mois lisibles
##   et loin des changements de couleur.
