import os
os.makedirs('catalogo', exist_ok=True)
for nombre in ['CATENTIDADRES.csv', 'CATCLUES.csv']:
    with open(f'catalogo_origen/{nombre}', 'r', encoding='latin1', newline='') as f:
        texto = f.read()
    with open(f'catalogo/{nombre}', 'w', encoding='utf-8', newline='') as g:
        g.write(texto)
    print(f'-> {nombre}: convertido a UTF-8')