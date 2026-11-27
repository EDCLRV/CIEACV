import pandas as pd

codigos_acv = tuple(f'I6{i}' for i in range(10))  # I60 a I69
LEER = dict(sep='|', chunksize=200000, encoding='latin1', dtype=str)


def limpiar_cols(df):
    df.columns = (df.columns
                  .str.replace('ï»¿', '', regex=False)
                  .str.replace('\ufeff', '', regex=False)
                  .str.strip())
    return df


def filtrar(archivo, condicion, salida):
    partes = []
    for chunk in pd.read_csv(archivo, **LEER):
        chunk = limpiar_cols(chunk)
        partes.append(chunk[condicion(chunk)])
    df = pd.concat(partes, ignore_index=True)
    df.to_csv(salida, index=False, encoding='utf-8-sig')
    print(f"-> {archivo}: {len(df)} filas")
    return df


print("Leyendo EGRESOS...")
df_egresos = filtrar(
    'Egresos_2026.txt',
    lambda c: c['AFECPRIN'].str.strip().str.upper().str.startswith(codigos_acv),
    'egresos_acv_2026.csv',
)
ids_acv = set(df_egresos['ID'].str.strip())
print(f"IDs únicos con ACV: {len(ids_acv)}")

print("Leyendo PROCEDIMIENTOS...")
filtrar('Procedimientos_2026.txt', lambda c: c['ID'].str.strip().isin(ids_acv), 'proced_acv_2026.csv')

print("Leyendo AFECCIONES...")
filtrar('Afecciones_2026.txt', lambda c: c['ID'].str.strip().isin(ids_acv), 'afec_acv_2026.csv')