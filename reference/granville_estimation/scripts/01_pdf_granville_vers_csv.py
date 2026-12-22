"""
Étape 1 (facultative, une seule fois) : PDF mensuel de Granville -> CSV.

Pourquoi : le site meteoconsult n'avait pas encore publié décembre 2027, mais
le tableau SHOM mensuel de Granville (« Association des plaisanciers de
Hérel ») existe en PDF. Ce script en extrait les marées au même format que ce
que 02_construire_marees.R extrait des pages HTML :
    jour, heure, maree, hauteur_gv, coefficient

Usage (depuis la racine du projet) :
    python scripts/01_pdf_granville_vers_csv.py data/input/granville_shom_pdf/202712.pdf
Le nom du PDF doit commencer par AAAAMM. Sortie :
    data/intermediate/granville_pdf_AAAA-MM.csv
Dépendance : pip install pdfplumber

Colonnes du tableau (16 colonnes, ligne = un jour) :
    0 jour de semaine | 1 n° du jour | 2-5 horaires de la porte du port (ignorés)
    6-9   pleines mers : matin h, matin m, soir h, soir m
    10-11 coefficients : matin, soir
    12-15 basses mers  : matin h, matin m, soir h, soir m
Chaque marée prend le coefficient de sa moitié de journée (matin / soir).

Limites connues :
  * Les « --:-- » / « --- » (pas de marée ce côté de minuit) sont ignorés.
  * Si un coefficient manque, on prend celui de l'autre moitié du jour.
  * Le PDF de décembre 2027 contient une erreur : la ligne du 6 décembre est
    une copie exacte de celle du 1er. Toute ligne identique à une ligne
    précédente est ignorée (avertissement) ; le trou est ensuite comblé par
    interpolation dans 02_construire_marees.R.
"""
import csv
import re
import sys
from pathlib import Path

import pdfplumber

if len(sys.argv) != 2:
    sys.exit(__doc__)

pdf_path = Path(sys.argv[1])
m = re.match(r"(\d{4})(\d{2})", pdf_path.stem)
if not m:
    sys.exit("Le nom du PDF doit commencer par AAAAMM (ex. 202712.pdf)")
annee, mois = int(m.group(1)), int(m.group(2))

# --- lecture du tableau ------------------------------------------------------
with pdfplumber.open(pdf_path) as pdf:
    tables = pdf.pages[0].extract_tables()
rows = max(tables, key=len)  # le plus grand tableau de la page = le calendrier

JOURS = {"LUN", "MAR", "MER", "JEU", "VEN", "SAM", "DIM"}
data = [r for r in rows if r[0] in JOURS and (r[1] or "").strip().isdigit()]


def num(x):
    """Texte -> None si vide ou '---' / '--:--'."""
    x = (x or "").strip()
    return None if x in {"", "---", "--:--"} else x


def heure(x):
    x = num(x)
    return x if x and re.fullmatch(r"\d{2}:\d{2}", x) else None


# --- une ligne de sortie par marée -------------------------------------------
out, vues = [], {}
for r in data:
    jour = int(r[1])

    cle = tuple(r[6:16])
    if cle in vues:
        print(f"ATTENTION : le {jour:02d}/{mois:02d} a exactement les memes valeurs que le "
              f"{vues[cle]:02d}/{mois:02d} (erreur du PDF) -> jour ignore", file=sys.stderr)
        continue
    vues[cle] = jour

    date = f"{annee:04d}-{mois:02d}-{jour:02d}"
    coef_m, coef_s = num(r[10]), num(r[11])
    # un coef peut manquer quand la marée du matin/soir tombe de l'autre côté
    # de minuit : on prend alors celui de l'autre moitié de la journée
    coef_m = coef_m or coef_s
    coef_s = coef_s or coef_m
    for h, hm, mar, coef in [
        (r[6],  r[7],  "haute", coef_m),
        (r[8],  r[9],  "haute", coef_s),
        (r[12], r[13], "basse", coef_m),
        (r[14], r[15], "basse", coef_s),
    ]:
        if heure(h):
            out.append([date, heure(h), mar, num(hm), coef])

# --- écriture ----------------------------------------------------------------
dest_dir = Path(__file__).resolve().parent.parent / "data" / "intermediate"
dest_dir.mkdir(parents=True, exist_ok=True)
dest = dest_dir / f"granville_pdf_{annee:04d}-{mois:02d}.csv"
with open(dest, "w", newline="", encoding="utf-8") as f:
    w = csv.writer(f)
    w.writerow(["jour", "heure", "maree", "hauteur_gv", "coefficient"])
    w.writerows(out)

print(f"{len(data)} jours lus, {len(out)} marees ecrites dans {dest}")
