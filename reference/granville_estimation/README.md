# Ancienne approche : estimation à partir de Granville (abandonnée)

**Archivé pour mémoire, non maintenu.** Les scripts d'ici ont été écrits pour l'ancienne
arborescence (ils lisent `00_config.R` et des chemins qui n'existent plus) : ils ne tournent
pas tels quels. Ils sont conservés pour la méthode.

## Contexte

En décembre 2026, les seules données de Bretteville-sur-Ay disponibles (scraping de
cabaigne.net d'août 2026, `data/bretteville_cabaigne_scrape_aout2026.xlsx`) s'arrêtaient au
23/09/2027 et n'avaient pas de coefficient. On a donc :

1. enregistré à la main les pages mensuelles de Granville sur meteoconsult.fr
   (janvier → novembre 2027) : `data/granville_meteoconsult_html/` (le site renvoie 403 aux scripts) ;
2. extrait décembre d'un PDF SHOM (`data/granville_shom_pdf/202712.pdf`,
   `scripts/01_pdf_granville_vers_csv.py` -> `data/granville_pdf_2027-12.csv`) ;
3. construit (`scripts/02_construire_marees_granville.R`) une table sur toute l'année :
   valeurs réelles de Bretteville quand elles existaient, **estimation** depuis Granville
   sinon (régression linéaire des hauteurs, décalage horaire médian de 18 min), et
   interpolation du 6 décembre (ligne erronée dans le PDF SHOM).

Sorties conservées : `data/marees_estimees_granville.xlsx` (+ `_formatted`),
`data/coefficients_granville_2027.xlsx`, `data/lunes_ancien.xlsx` (phases de lune saisies
à la main, origine non documentée).

## Pourquoi c'est abandonné

Le PDF « calendrier 2027 » de cabaigne.net (22/12/2026), qui donne toute l'année pour
Bretteville avec coefficients et lune, a été comparé à cette table (1411 marées chacune) :

| Élément | Résultat de la comparaison |
|---|---|
| 1027 marées réelles (01/01 → 23/09) | identiques au PDF cabaigne (écart 0) |
| 380 marées estimées (24/09 → 31/12) | écart horaire moyen 16 min (max 54 min) ; écart de hauteur moyen 0,17 m (max 0,74 m) |
| 4 marées interpolées (6 déc.) | écart de 32 min / 0,46 m au plus ; coefficient 38 estimé contre 41/39 réels |
| Coefficients Granville | identiques à ±1 sur la plupart des marées, **mais 7 à 8 points de moins du 1er au 5 décembre** (68 au lieu de 75 le 1er) |
| 49 phases de lune | identiques à `lunes_ancien.xlsx` |

Conclusion : la source cabaigne est complète, cohérente avec ce qu'on avait déjà, et plus
exacte que les estimations. La chaîne actuelle n'utilise plus que cette source.
