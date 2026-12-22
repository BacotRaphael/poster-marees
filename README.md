# Affiche « Horaires de la cuisson du pain – 2027 »

Affiche des marées 2027 pour **Bretteville-sur-Ay** (Cotentin ouest) : pour chaque jour,
les heures et hauteurs des pleines et basses mers, le coefficient de marée et les phases
de lune, le tout sur une courbe par mois. Format 14 × 20 pouces, PDF.
Inspirée du « Calendrier des marées » (affiche rayée ou unie) de Les-marées.com.

Résultat final : [`output/horaire_marees_final_2027.pdf`](output/horaire_marees_final_2027.pdf)

## En deux mots

Un seul PDF d'entrée (le calendrier 2027 de Bretteville-sur-Ay édité par cabaigne.net) donne
toutes les données : marées, hauteurs, coefficients et phases de lune pour toute l'année. On
l'extrait en CSV, on contrôle et on formate la table, puis on fait le poster avec ggplot.

## Arborescence

```
poster marees/
├── README.md
├── scripts/
│   ├── 00_config.R                      chemins communs (sourcé par les scripts R)
│   ├── 01_cabaigne_pdf_vers_csv.py      PDF cabaigne -> 2 CSV                  (python)
│   ├── 02_assembler_marees.R            contrôles + table des marées           (R)
│   ├── 03_formater_donnees.R            colonnes utiles au graphique           (R)
│   └── 04_graphique_affiche.R           dessin + export PDF                    (R)
├── data/
│   ├── input/cabaigne_27.pdf            LA source (13 pages : couverture + 1 page par mois)
│   ├── intermediate/                    produits re-générables
│   │   ├── bretteville_cabaigne_2027.csv    1411 marées : jour, heure, maree, hauteur, coefficient
│   │   └── lunes_cabaigne_2027.csv          49 phases de lune
│   └── output/
│       ├── marees_bretteville_sur_ay.xlsx           table contrôlée (colonne `source` = cabaigne)
│       └── marees_bretteville_sur_ay_formatted.xlsx même chose + colonnes du graphique
├── output/horaire_marees_final_2027.pdf         l'affiche
└── reference/                           historique, NON utilisé par la chaîne actuelle
    ├── granville_estimation/            ancienne approche (voir son README)
    └── scrape_cabaigne_aout2026.R       premier scraper de cabaigne.net (août 2026)
```

## Comment lancer tout ca

Ordre : `01` → `02` → `03` → `04`.
Sous RStudio, ouvrir un script et l'exécuter (le dossier de travail se place tout seul sur
`scripts/`). En ligne de commande : se placer dans `scripts/` puis `Rscript 02_assembler_marees.R`, etc.
Les polices (Roboto, Montserrat) sont téléchargées depuis Google Fonts : internet requis pour `04`.

```
python scripts/01_cabaigne_pdf_vers_csv.py data/input/cabaigne_27.pdf    # depuis la racine
```

Dépendances : R ≥ 4.x avec `dplyr openxlsx tidyverse rio lubridate ggh4x ggtext sysfonts
showtext patchwork rstudioapi` ; Python avec `pdfplumber`.
Les scripts ont été relancés de bout en bout dans ce dossier le 22/12/2026.

## D'où viennent les données

`data/input/cabaigne_27.pdf` : « Calendrier des marées 2027 – Bretteville-sur-Ay », édité par
cabaigne.net le **22/12/2026** (lien « toute l'année » de
cabaigne.net/france/normandie/bretteville-sur-ay/horaire-marees/mois/all/). Il contient, jour par
jour : pleines et basses mers (heure + hauteur en m, heure légale), **coefficient de chaque pleine
mer**, lever/coucher du soleil (non utilisé) et phases de lune. Les coefficients sont calculés
comme le SHOM à partir des ondes de marée à Brest (valeur nationale).
Le site avertit que ces données « ne conviennent pas à la navigation » (modèle harmonique).

L'extraction (étape 01) lit le PDF **par position de colonne** et non par découpage du texte :
un jour peut n'avoir que 3 marées (une pleine ou basse mer tombe de l'autre côté de minuit), ce
qui décalerait un découpage de texte.

## Contrôles automatiques (étape 02)

Le script s'arrête si : il ne trouve pas 365 jours du 01/01 au 31/12/2027 ; si une heure est
illisible ou en double ; si haute et basse n'alternent pas strictement ; si deux marées
consécutives sont séparées de moins de 4 h ou plus de 9 h ; si une hauteur manque ; ou s'il
manque le coefficient d'une pleine mer. Résultat actuel : 1411 marées, hauteurs 0,21–12,50 m,
coefficients 24–112, aucune anomalie.

## A savoir

* **Coefficient des basses mers** : cabaigne ne le donne que pour les pleines mers. L'étape 02
  donne à chaque basse mer le coefficient de la pleine mer de la **même demi-journée** (1re basse
  mer du jour avec la 1re pleine mer = « matin », 2e avec la 2e = « soir »). Les ronds de
  l'affiche, posés une fois par « cycle » (une haute + une basse consécutives, groupées deux par
  deux dans l'ordre chronologique) sur la basse mer, affichent donc ce coefficient « matin/soir ».
  Ce choix reproduit à ±1–2 points l'affiche imprimée à partir des données Granville ; sur
  quelques jours (marée décalée autour de minuit) le rond peut afficher le coefficient de la
  pleine mer voisine, à quelques points près.
* Heures en **heure légale** (UTC+1 / UTC+2 selon la saison), comme sur la source.
* Le dernier cycle de l'année (31/12) ne contient qu'une marée : pas de rond de coefficient.

## Régler l'affiche (`04_graphique_affiche.R`)

Tout est regroupé dans la section « 2. Réglages visuels » : couleurs, polices, palette des
3 bandes de fond, texte plus clair à partir de septembre (`mois_fonce`, `col_text_fonce`),
position des titres de mois, caption.

**Piège principal** : les frontières entre bandes de couleur (`breaks`) sont une fraction de la
hauteur de page, calée à la main pour tomber entre deux mois. Changer `panel.spacing.y`,
`plot.margin`, le caption, la taille du texte ou le format du PDF décale les mois : il faut
alors re-régler `breaks` (voir le bloc `ATTENTION` en tête du script). Le caption lui-même
est compensé par une marge basse réduite pour ne rien décaler.

Choix de mise en forme : mois en français sans dépendre de la locale de R (liste codée en
dur), initiales de jours françaises L M M J V S D, hauteurs à une décimale avec virgule.

## Pour l'impression

* Format 14 × 20 pouces. Le plus petit texte (heures/hauteurs) fait environ 5 pt à cette
  taille : en A3 il tomberait à ~4 pt, trop petit ; A2 ou plus conseillé.
* Fond blanc (pas de transparence), marge blanche d'environ 4 mm autour du cadre : vérifier
  qu'elle dépasse la marge non imprimable de l'imprimante.

## Reste à faire / idées

* Ajouter une **légende** sur l'affiche (rond jaune = coefficient ≥ 100, rond noir/blanc =
  pleine/nouvelle lune, heure légale, source des données). Aujourd'hui seul le caption d'inspiration existe.
* Contraste de septembre à décembre : les noms de jours, titres de mois, libellés « MARÉE
  HAUTE/BASSE » et la courbe sont en gris foncé sur bleu foncé.
* Début et fin de chaque spline : pas de donnée avant/après, la vague paraît trop grande.
* Le PDF contient aussi lever/coucher du soleil : non exploités.
* Autres pistes dans le bloc de commentaires en fin de `04_graphique_affiche.R`.

## Pour une autre année

Refaire un PDF équivalent depuis cabaigne.net (page « toute l'année »), le déposer dans
`data/input/`, adapter l'année en dur dans `02_assembler_marees.R` (contrôle des 365 jours),
dans `03_formater_donnees.R` et dans le titre/caption de `04_graphique_affiche.R`, puis re-caler
les bandes de couleur dans `04`.

## Le dossier `reference/`

Historique, **non utilisé par la chaîne actuelle** :
* `granville_estimation/` : l'approche des premières versions. Le scraping de cabaigne.net
  d'août 2026 s'arrêtait au 23/09/2027 et n'avait pas de coefficient ; on le complétait avec les
  marées de Granville (meteoconsult.fr + PDF SHOM) et on **estimait** la fin de l'année. Le PDF
  cabaigne « toute l'année » a rendu cela inutile ; le README du dossier donne la comparaison chiffrée.
* `scrape_cabaigne_aout2026.R` : le scraper d'origine de cabaigne.net (plus un calendrier de
  coefficients de Brest abandonné depuis). Chemins non adaptés à cette arborescence.

## Sources et crédits

Marées, coefficients et phases de lune de Bretteville-sur-Ay : cabaigne.net · Inspiration :
« Calendrier des marées », Les-marées.com · Conception : R. Bacot.
