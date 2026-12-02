#!/usr/bin/env python3
"""RF + SHAP sobre gold.vista_modelo_acv (18 variables).
Uso: python script/randomforest_shap.py [--objetivo estancia|subtipo] [--umbral 7]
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
CSV = os.path.join(RAIZ, "dataset", "dataset_modelo_acv.csv")
if not os.path.exists(CSV):
    CSV = os.path.join(RAIZ, "dataset", "dataset_sobrevivientes_acv.csv")
OUT = os.path.join(RAIZ, "resultados", f"rf_shap_{args.objetivo}")
os.makedirs(OUT, exist_ok=True)

df = pd.read_csv(CSV)
for c in df.columns:
    if df[c].dtype == bool:
        df[c] = df[c].astype(int)
    elif not pd.api.types.is_numeric_dtype(df[c]):
        vals = set(df[c].dropna().astype(str).str.lower().unique())
        if vals and vals <= {"t", "f", "true", "false"}:
            df[c] = df[c].astype(str).str.lower().isin(["t", "true"]).astype(int)

if args.objetivo == "estancia":
    y = (df["dias_esta"] >= args.umbral).astype(int)
    nombres = ["estancia corta", f"estancia >= {args.umbral} d"]
    X = df.drop(columns=["id", "clues", "dias_esta", "subtipo_acv"], errors="ignore")
    X["subtipo_hemorragico"] = (df["subtipo_acv"] == "HEMORRAGICO").astype(int)
else:
    y = (df["subtipo_acv"] == "HEMORRAGICO").astype(int)
    X = df.drop(columns=["id", "clues", "subtipo_acv"], errors="ignore")
    nombres = ["isquemico", "hemorragico"]

cat_codigos = ["servicioingre", "entidad", "estado_conyugal_key", "vez"]
cat = [c for c in cat_codigos if c in X.columns]
cat += [c for c in X.columns if not pd.api.types.is_numeric_dtype(X[c]) and c not in cat]
X[cat] = X[cat].astype(str)
X = pd.get_dummies(X, columns=cat, dummy_na=False)
if "edad" in X:
    X["edad"] = X["edad"].fillna(X["edad"].median())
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
imp = imp.sort_values("shap_abs_medio", ascending=False)
imp.to_csv(os.path.join(OUT, "importancia_shap.csv"), index=False)

shap.summary_plot(sv, muestra, show=False, max_display=20)
plt.tight_layout(); plt.savefig(os.path.join(OUT, "shap_beeswarm.png"), dpi=150); plt.close()
shap.summary_plot(sv, muestra, plot_type="bar", show=False, max_display=20)
plt.tight_layout(); plt.savefig(os.path.join(OUT, "shap_barras.png"), dpi=150); plt.close()
for v in imp.variable.head(3):
    shap.dependence_plot(v, sv, muestra, show=False)
    plt.tight_layout(); plt.savefig(os.path.join(OUT, f"shap_dep_{v}.png"), dpi=150); plt.close()
print("SHAP general listo:", OUT)

# ---------- Comparacion hemorragico vs isquemico (solo objetivo estancia) ----------
if args.objetivo == "estancia":
    hem_m = muestra["subtipo_hemorragico"].values == 1

    comp = pd.DataFrame({
        "variable": muestra.columns,
        "shap_abs_hemorragico": np.abs(sv[hem_m]).mean(0),
        "shap_abs_isquemico": np.abs(sv[~hem_m]).mean(0),
        "shap_medio_hemorragico": sv[hem_m].mean(0),
        "shap_medio_isquemico": sv[~hem_m].mean(0),
    })
    comp["dif_abs_hem_menos_isq"] = comp["shap_abs_hemorragico"] - comp["shap_abs_isquemico"]
    comp = comp.sort_values("shap_abs_hemorragico", ascending=False)
    comp.to_csv(os.path.join(OUT, "shap_comparacion_subtipo.csv"), index=False)

    for nombre, mask in [("hemorragico", hem_m), ("isquemico", ~hem_m)]:
        shap.summary_plot(sv[mask], muestra[mask], show=False, max_display=15)
        plt.title(f"SHAP - {nombre} (n={mask.sum()})")
        plt.tight_layout(); plt.savefig(os.path.join(OUT, f"shap_beeswarm_{nombre}.png"), dpi=150); plt.close()

    top = comp.head(12).iloc[::-1]
    pos = np.arange(len(top))
    plt.figure(figsize=(8, 6))
    plt.barh(pos - 0.2, top["shap_abs_hemorragico"], 0.4, label="Hemorragico")
    plt.barh(pos + 0.2, top["shap_abs_isquemico"], 0.4, label="Isquemico")
    plt.yticks(pos, top["variable"]); plt.xlabel("|SHAP| medio"); plt.legend()
    plt.tight_layout(); plt.savefig(os.path.join(OUT, "shap_comparacion_subtipo.png"), dpi=150); plt.close()

    desc = df.assign(prolongada=y.values).groupby("subtipo_acv").agg(
        n=("id", "size"), edad_prom=("edad", "mean"), dias_prom=("dias_esta", "mean"),
        pct_prolongada=("prolongada", "mean"), pct_hta=("hipertension", "mean"),
        pct_dm=("diabetes", "mean"), n_afecciones_prom=("n_afecciones", "mean"),
        n_proced_prom=("n_procedimientos", "mean")).round(3)
    desc.to_csv(os.path.join(OUT, "descriptivo_por_subtipo.csv"))

    with open(os.path.join(OUT, "metricas_por_subtipo.txt"), "w") as f:
        for nombre, v in [("hemorragico", 1), ("isquemico", 0)]:
            m = X["subtipo_hemorragico"] == v
            Xs = X[m].drop(columns=["subtipo_hemorragico"]); ys = y[m]
            r = RandomForestClassifier(n_estimators=200, min_samples_leaf=5,
                                       class_weight="balanced", n_jobs=2, random_state=42)
            a = cross_val_score(r, Xs, ys, cv=StratifiedKFold(3, shuffle=True, random_state=42),
                                scoring="roc_auc")
            f.write(f"{nombre}: n={m.sum()} prevalencia={ys.mean():.3f} AUC CV3={a.mean():.3f}\n")
    print(desc); print(open(os.path.join(OUT, "metricas_por_subtipo.txt")).read())
print("Listo:", OUT)
