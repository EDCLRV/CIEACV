#!/usr/bin/env python3
"""RF + SHAP sobre gold.vista_sobrevivientes_acv.
Uso: python script/randomforest_shap.py [--objetivo estancia|subtipo]
Requiere: pip install pandas scikit-learn shap matplotlib
"""
import argparse, os
import numpy as np, pandas as pd, matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import shap
from sklearn.ensemble import RandomForestClassifier
from sklearn.model_selection import train_test_split, StratifiedKFold, cross_val_score
from sklearn.metrics import roc_auc_score, classification_report, confusion_matrix

ap = argparse.ArgumentParser()
ap.add_argument("--objetivo", choices=["estancia", "subtipo"], default="estancia")
ap.add_argument("--umbral", type=int, default=7)
args = ap.parse_args()

RAIZ = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
CSV = os.path.join(RAIZ, "dataset", "dataset_sobrevivientes_acv.csv")
OUT = os.path.join(RAIZ, "resultados", f"rf_shap_{args.objetivo}")
os.makedirs(OUT, exist_ok=True)

df = pd.read_csv(CSV)
for c in df.columns:
    if df[c].dtype == object and set(df[c].dropna().unique()) <= {"t", "f", "true", "false"}:
        df[c] = df[c].isin(["t", "true"]).astype(int)
    elif df[c].dtype == bool:
        df[c] = df[c].astype(int)

if args.objetivo == "estancia":
    y = (df["dias_esta"] >= args.umbral).astype(int)
    excluir = ["id", "clues", "dias_esta", "subtipo_acv"]
    nombres = ["estancia corta", f"estancia >= {args.umbral} d"]
    X = df.drop(columns=excluir, errors="ignore")
    X["subtipo_hemorragico"] = (df["subtipo_acv"] == "HEMORRAGICO").astype(int)
else:
    y = (df["subtipo_acv"] == "HEMORRAGICO").astype(int)
    X = df.drop(columns=["id", "clues", "subtipo_acv"], errors="ignore")
    nombres = ["isquemico", "hemorragico"]

cat_codigos = ["servicioingre", "entidad", "estado_conyugal_key", "vez"]

cat = [c for c in cat_codigos if c in X.columns]
cat += [c for c in X.columns if X[c].dtype == object and c not in cat]
X[cat] = X[cat].astype(str)
X = pd.get_dummies(X, columns=cat, dummy_na=False)
X = X.fillna({"edad": X["edad"].median()}) if "edad" in X else X
X = X.astype(float)

Xtr, Xte, ytr, yte = train_test_split(X, y, test_size=0.25, stratify=y, random_state=42)
rf = RandomForestClassifier(n_estimators=500, min_samples_leaf=5, max_features="sqrt",
                            class_weight="balanced", n_jobs=-1, random_state=42)
rf.fit(Xtr, ytr)

proba = rf.predict_proba(Xte)[:, 1]
auc_cv = cross_val_score(rf, X, y, cv=StratifiedKFold(5, shuffle=True, random_state=42),
                         scoring="roc_auc", n_jobs=1)
with open(os.path.join(OUT, "metricas.txt"), "w") as f:
    f.write(f"Objetivo: {args.objetivo}  prevalencia={y.mean():.3f}  n={len(y)}\n")
    f.write(f"AUC test: {roc_auc_score(yte, proba):.3f}\n")
    f.write(f"AUC CV5: {auc_cv.mean():.3f} +/- {auc_cv.std():.3f}\n\n")
    f.write(classification_report(yte, rf.predict(Xte), target_names=nombres))
    f.write("\n" + str(confusion_matrix(yte, rf.predict(Xte))))
print(open(os.path.join(OUT, "metricas.txt")).read())

muestra = Xte.sample(min(1500, len(Xte)), random_state=42)
sv = shap.TreeExplainer(rf).shap_values(muestra)
if isinstance(sv, list):
    sv = sv[1]
elif sv.ndim == 3:
    sv = sv[:, :, 1]

imp = pd.DataFrame({"variable": muestra.columns, "shap_abs_medio": np.abs(sv).mean(0)})
imp.sort_values("shap_abs_medio", ascending=False).to_csv(
    os.path.join(OUT, "importancia_shap.csv"), index=False)

shap.summary_plot(sv, muestra, show=False, max_display=20)
plt.tight_layout(); plt.savefig(os.path.join(OUT, "shap_beeswarm.png"), dpi=150); plt.close()
shap.summary_plot(sv, muestra, plot_type="bar", show=False, max_display=20)
plt.tight_layout(); plt.savefig(os.path.join(OUT, "shap_barras.png"), dpi=150); plt.close()
for v in imp.sort_values("shap_abs_medio", ascending=False).variable.head(3):
    shap.dependence_plot(v, sv, muestra, show=False)
    plt.tight_layout(); plt.savefig(os.path.join(OUT, f"shap_dep_{v}.png"), dpi=150); plt.close()
print("Listo:", OUT)
#!/usr/bin/env python3
"""RF + SHAP sobre gold.vista_sobrevivientes_acv.
Uso: python script/randomforest_shap.py [--objetivo estancia|subtipo]
Requiere: pip install pandas scikit-learn shap matplotlib
"""
import argparse, os
import numpy as np, pandas as pd, matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import shap
from sklearn.ensemble import RandomForestClassifier
from sklearn.model_selection import train_test_split, StratifiedKFold, cross_val_score
from sklearn.metrics import roc_auc_score, classification_report, confusion_matrix

ap = argparse.ArgumentParser()
ap.add_argument("--objetivo", choices=["estancia", "subtipo"], default="estancia")
ap.add_argument("--umbral", type=int, default=7)
args = ap.parse_args()

RAIZ = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
CSV = os.path.join(RAIZ, "dataset", "dataset_sobrevivientes_acv.csv")
OUT = os.path.join(RAIZ, "resultados", f"rf_shap_{args.objetivo}")
os.makedirs(OUT, exist_ok=True)

df = pd.read_csv(CSV)
for c in df.columns:
    if df[c].dtype == object and set(df[c].dropna().unique()) <= {"t", "f", "true", "false"}:
        df[c] = df[c].isin(["t", "true"]).astype(int)
    elif df[c].dtype == bool:
        df[c] = df[c].astype(int)

if args.objetivo == "estancia":
    y = (df["dias_esta"] >= args.umbral).astype(int)
    excluir = ["id", "clues", "dias_esta", "subtipo_acv"]
    nombres = ["estancia corta", f"estancia >= {args.umbral} d"]
    X = df.drop(columns=excluir, errors="ignore")
    X["subtipo_hemorragico"] = (df["subtipo_acv"] == "HEMORRAGICO").astype(int)
else:
    y = (df["subtipo_acv"] == "HEMORRAGICO").astype(int)
    X = df.drop(columns=["id", "clues", "subtipo_acv"], errors="ignore")
    nombres = ["isquemico", "hemorragico"]

cat_codigos = ["servicioingre", "entidad", "estado_conyugal_key", "vez"]

cat = [c for c in cat_codigos if c in X.columns]
cat += [c for c in X.columns if X[c].dtype == object and c not in cat]
X[cat] = X[cat].astype(str)
X = pd.get_dummies(X, columns=cat, dummy_na=False)
X = X.fillna({"edad": X["edad"].median()}) if "edad" in X else X
X = X.astype(float)

Xtr, Xte, ytr, yte = train_test_split(X, y, test_size=0.25, stratify=y, random_state=42)
rf = RandomForestClassifier(n_estimators=500, min_samples_leaf=5, max_features="sqrt",
                            class_weight="balanced", n_jobs=-1, random_state=42)
rf.fit(Xtr, ytr)

proba = rf.predict_proba(Xte)[:, 1]
auc_cv = cross_val_score(rf, X, y, cv=StratifiedKFold(5, shuffle=True, random_state=42),
                         scoring="roc_auc", n_jobs=1)
with open(os.path.join(OUT, "metricas.txt"), "w") as f:
    f.write(f"Objetivo: {args.objetivo}  prevalencia={y.mean():.3f}  n={len(y)}\n")
    f.write(f"AUC test: {roc_auc_score(yte, proba):.3f}\n")
    f.write(f"AUC CV5: {auc_cv.mean():.3f} +/- {auc_cv.std():.3f}\n\n")
    f.write(classification_report(yte, rf.predict(Xte), target_names=nombres))
    f.write("\n" + str(confusion_matrix(yte, rf.predict(Xte))))
print(open(os.path.join(OUT, "metricas.txt")).read())

muestra = Xte.sample(min(1500, len(Xte)), random_state=42)
sv = shap.TreeExplainer(rf).shap_values(muestra)
if isinstance(sv, list):
    sv = sv[1]
elif sv.ndim == 3:
    sv = sv[:, :, 1]

imp = pd.DataFrame({"variable": muestra.columns, "shap_abs_medio": np.abs(sv).mean(0)})
imp.sort_values("shap_abs_medio", ascending=False).to_csv(
    os.path.join(OUT, "importancia_shap.csv"), index=False)

shap.summary_plot(sv, muestra, show=False, max_display=20)
plt.tight_layout(); plt.savefig(os.path.join(OUT, "shap_beeswarm.png"), dpi=150); plt.close()
shap.summary_plot(sv, muestra, plot_type="bar", show=False, max_display=20)
plt.tight_layout(); plt.savefig(os.path.join(OUT, "shap_barras.png"), dpi=150); plt.close()
for v in imp.sort_values("shap_abs_medio", ascending=False).variable.head(3):
    shap.dependence_plot(v, sv, muestra, show=False)
    plt.tight_layout(); plt.savefig(os.path.join(OUT, f"shap_dep_{v}.png"), dpi=150); plt.close()
print("Listo:", OUT)
