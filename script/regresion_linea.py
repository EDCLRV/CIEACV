#!/usr/bin/env python3
"""Regresion lineal (OLS) de log(1+dias_esta) en sobrevivientes ACV.
pip install pandas statsmodels matplotlib
"""
import os, numpy as np, pandas as pd, matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import statsmodels.formula.api as smf

RAIZ = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(RAIZ, "resultados", "regresion_lineal"); os.makedirs(OUT, exist_ok=True)
df = pd.read_csv(os.path.join(RAIZ, "dataset", "dataset_sobrevivientes_acv.csv"))

COLUMNAS = ["id", "subtipo_acv", "edad", "sexo", "dias_esta", "estado_conyugal_key",
            "servicioingre", "entidad", "vez", "institucion", "nivel_atencion",
            "hipertension", "diabetes", "n_afecciones", "tomografia", "resonancia",
            "neurocirugia", "n_procedimientos"]
faltan = [c for c in COLUMNAS if c not in df.columns]
if faltan:
    raise SystemExit(f"Faltan columnas: {faltan}\nDisponibles: {list(df.columns)}")
df = df[COLUMNAS].dropna(subset=["dias_esta", "edad"]).copy()

for c in ["sexo", "estado_conyugal_key", "servicioingre", "entidad", "vez", "institucion", "nivel_atencion"]:
    df[c] = df[c].astype(str)
df["hemorragico"] = (df["subtipo_acv"].str.upper() == "HEMORRAGICO").astype(int)
df["edad_decada"] = df["edad"] / 10
df["log_dias"] = np.log1p(df["dias_esta"])

base = ("hemorragico + edad_decada + C(sexo) + C(estado_conyugal_key) + C(servicioingre) + "
        "C(entidad) + C(vez) + C(institucion) + C(nivel_atencion) + hipertension + diabetes + n_afecciones")
proc = " + tomografia + resonancia + neurocirugia + n_procedimientos"
modelos = {"completo": base + proc, "sin_procedimientos": base}

resumen = []
for nombre, rhs in modelos.items():
    m = smf.ols("log_dias ~ " + rhs, data=df).fit(cov_type="HC3")
    ci = m.conf_int()
    t = pd.DataFrame({"coef": m.params, "ic_inf": ci[0], "ic_sup": ci[1], "p": m.pvalues})
    t["cambio_pct"] = (np.exp(t["coef"]) - 1) * 100
    t.round(4).to_csv(os.path.join(OUT, f"coeficientes_{nombre}.csv"))
    resumen.append(f"{nombre}: n={int(m.nobs)}  R2={m.rsquared:.3f}  R2aj={m.rsquared_adj:.3f}  AIC={m.aic:.0f}")
    clave = t.loc[[i for i in t.index if not i.startswith("C(")]].drop("Intercept")
    print(f"\n== {nombre} ==\n", clave.round(4).to_string())
    if nombre == "completo":
        plt.figure(figsize=(6, 4.5)); plt.scatter(m.fittedvalues, m.resid, s=6, alpha=.4)
        plt.axhline(0, color="k", lw=1); plt.xlabel("Ajustado"); plt.ylabel("Residuo")
        plt.tight_layout(); plt.savefig(os.path.join(OUT, "residuos_vs_ajustado.png"), dpi=150); plt.close()

open(os.path.join(OUT, "resumen.txt"), "w").write("\n".join(resumen))
print("\n".join(resumen))