import pandas as pd
from sklearn.model_selection import train_test_split
from sklearn.ensemble import RandomForestClassifier
from sklearn.metrics import classification_report, roc_auc_score

df = pd.read_csv("dataset_integrado_acv.csv")
y = df["es_defuncion"]
X = df.drop(columns=["id_hecho", "es_defuncion", "codigo_cie10"])
X["edad"] = X["edad"].fillna(X["edad"].median())
X = pd.get_dummies(X, columns=["subtipo_acv", "institucion", "entidad", "sexo"], drop_first=True)

Xtr, Xte, ytr, yte = train_test_split(X, y, test_size=0.2, stratify=y, random_state=42)
rf = RandomForestClassifier(n_estimators=300, class_weight="balanced", random_state=42, n_jobs=-1)
rf.fit(Xtr, ytr)
print(classification_report(yte, rf.predict(Xte)))
print("AUC:", roc_auc_score(yte, rf.predict_proba(Xte)[:, 1]))
pd.Series(rf.feature_importances_, X.columns).nlargest(10)