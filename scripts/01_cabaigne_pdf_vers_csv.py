"""
Étape 1 : PDF « Calendrier des marées 2027 » de cabaigne.net -> CSV.

Le PDF (édité depuis cabaigne.net/.../bretteville-sur-ay/horaire-marees/mois/all/)
donne, pour Bretteville-sur-Ay, TOUTE l'année 2027 : pleines et basses mers
(heure + hauteur), coefficient de chaque pleine mer, phases de lune.
Une page de couverture puis une page par mois.

Usage (depuis la racine du projet) :
    python scripts/01_cabaigne_pdf_vers_csv.py data/input/cabaigne_27.pdf
Sorties (data/intermediate/) :
    bretteville_cabaigne_2027.csv   jour, heure, maree, hauteur, coefficient
    lunes_cabaigne_2027.csv         type, jour
Dépendance : pip install pdfplumber

Lecture par POSITION des colonnes (et non par découpage du texte), car un jour
peut n'avoir qu'une seule pleine ou basse mer d'un côté de minuit : le texte
brut « glisserait » alors d'une colonne à l'autre. Colonnes (x0, en points) :
    34  jour            77/105/125  pleine mer 1 : heure / hauteur / coef.
    153/181/202  pleine mer 2       230/258  basse mer 1 : heure / hauteur
    307/335  basse mer 2            383  soleil            >= 440  lune
Heures locales (Europe/Paris), changements d'heure compris. Hauteurs en mètres.

Le coefficient n'est donné que pour les PLEINES mers ; il est laissé vide pour
les basses mers (03_formater_donnees.R reprend alors celui du cycle).
"""
import csv
import re
import sys
from pathlib import Path

import pdfplumber

if len(sys.argv) != 2:
    sys.exit(__doc__)

pdf_path = Path(sys.argv[1])
dest_dir = Path(__file__).resolve().parent.parent / "data" / "intermediate"
dest_dir.mkdir(parents=True, exist_ok=True)

MOIS = ["janvier", "février", "mars", "avril", "mai", "juin", "juillet",
        "août", "septembre", "octobre", "novembre", "décembre"]
HEURE = re.compile(r"\d{2}:\d{2}$")

# (borne gauche de colonne, type, rôle) ; une valeur appartient à la dernière colonne
# dont la borne gauche est <= x0 du mot.
COLONNES = [(70, "haute", 1), (146, "haute", 2), (222, "basse", 1), (300, "basse", 2)]


def colonne(x0):
    """Index de la marée (0..3) dans la ligne, ou None si hors zone marées."""
    if x0 < 70 or x0 >= 370:
        return None
    return max(i for i, (g, _, _) in enumerate(COLONNES) if x0 >= g)


def virg(x):
    return x.replace(",", ".")


marees, lunes = [], []
with pdfplumber.open(pdf_path) as pdf:
    for page in pdf.pages[1:]:                      # la page 1 est la couverture
        mots = page.extract_words(extra_attrs=["fontname", "size"])
        titre = " ".join(w["text"] for w in mots if w["top"] < 90).lower()
        m = re.search(r"(" + "|".join(MOIS) + r")\s+(\d{4})", titre)
        if not m:
            continue
        mois, annee = MOIS.index(m.group(1)) + 1, int(m.group(2))

        # une ligne = un jour : repérée par son numéro en gras, colonne x0 ~ 34
        jours = sorted(
            [w for w in mots if w["x0"] < 60 and w["text"].isdigit() and "Bold" in w["fontname"]
             and w["size"] > 7.5],
            key=lambda w: w["top"],
        )
        if not jours:
            continue
        bornes = [j["top"] - 3 for j in jours] + [jours[-1]["top"] + 17]

        for k, j in enumerate(jours):
            date = f"{annee:04d}-{mois:02d}-{int(j['text']):02d}"
            ligne = [w for w in mots if bornes[k] <= w["top"] < bornes[k + 1]]
            ligne.sort(key=lambda w: (w["x0"], w["top"]))

            cases = {i: {} for i in range(4)}
            for w in ligne:
                i = colonne(w["x0"])
                if i is None:
                    continue
                t = w["text"]
                if HEURE.match(t):
                    cases[i]["heure"] = t
                elif re.fullmatch(r"\d+,\d+", t):
                    cases[i]["hauteur"] = virg(t)
                elif t.isdigit() and "Bold" in w["fontname"] and w["size"] < 7.5:
                    cases[i]["coef"] = t           # petit chiffre gras = coefficient

            for i, (_, typ, _) in enumerate(COLONNES):
                c = cases[i]
                if "heure" in c:
                    marees.append([date, c["heure"], typ, c.get("hauteur", ""), c.get("coef", "")])

            # phase de lune : texte à droite (x0 >= 440), symbole ●◐○◑ ignoré
            txt = " ".join(w["text"] for w in ligne if w["x0"] >= 440)
            txt = re.sub(r"[●◐○◑◒◓]", "", txt).strip()
            if txt:
                lunes.append([txt, date])

marees.sort(key=lambda r: (r[0], r[1]))

with open(dest_dir / "bretteville_cabaigne_2027.csv", "w", newline="", encoding="utf-8") as f:
    w = csv.writer(f)
    w.writerow(["jour", "heure", "maree", "hauteur", "coefficient"])
    w.writerows(marees)
with open(dest_dir / "lunes_cabaigne_2027.csv", "w", newline="", encoding="utf-8") as f:
    w = csv.writer(f)
    w.writerow(["type", "jour"])
    w.writerows(lunes)

print(f"{len(marees)} marées et {len(lunes)} phases de lune écrites dans {dest_dir}")
