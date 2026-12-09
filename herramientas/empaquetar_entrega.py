"""Arma el ZIP de entrega de la C4: VJ_C4_Apellido1_Apellido2_Apellido3.zip

Uso (desde la raíz del proyecto):
    python herramientas/empaquetar_entrega.py Apellido1 Apellido2 Apellido3

Incluye el proyecto sin .godot/ (ni .git, .agents, .claude ni la carpeta de evaluaciones).
Si existe exportar/windows/DEEPER.exe, también lo mete en ejecutable/.
El ZIP queda en entrega/.
"""
import os
import sys
import zipfile

EXCLUIR_CARPETAS = {".godot", ".git", ".agents", ".claude", "evas", "exportar", "entrega", "__pycache__", "graphify-out"}
EXCLUIR_ARCHIVOS = {"skills-lock.json", ".graphifyignore"}


def main() -> None:
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(1)
    raiz = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    nombre = "VJ_C4_" + "_".join(sys.argv[1:]) + ".zip"
    os.makedirs(os.path.join(raiz, "entrega"), exist_ok=True)
    destino = os.path.join(raiz, "entrega", nombre)
    total = 0
    with zipfile.ZipFile(destino, "w", zipfile.ZIP_DEFLATED) as zf:
        for carpeta, subcarpetas, archivos in os.walk(raiz):
            subcarpetas[:] = [c for c in subcarpetas if c not in EXCLUIR_CARPETAS]
            for archivo in archivos:
                if archivo in EXCLUIR_ARCHIVOS:
                    continue
                ruta = os.path.join(carpeta, archivo)
                zf.write(ruta, os.path.join("DEEPER", os.path.relpath(ruta, raiz)))
                total += 1
        exe = os.path.join(raiz, "exportar", "windows", "DEEPER.exe")
        if os.path.exists(exe):
            zf.write(exe, "DEEPER/ejecutable/DEEPER.exe")
            total += 1
        else:
            print("Aviso: no hay exportar/windows/DEEPER.exe; expórtalo antes desde Godot.")
    print(f"{nombre}: {total} archivos, {os.path.getsize(destino) / 1e6:.1f} MB -> {destino}")


if __name__ == "__main__":
    main()
