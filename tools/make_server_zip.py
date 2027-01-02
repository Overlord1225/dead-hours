"""Builds build/DeadHours-windows.zip from the exported Windows game. Run after each export."""
import os
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FILES = {"DeadHours.exe": "build", "DeadHours.console.exe": "build", "start-server.bat": "tools",
         "server-instructions.txt": "tools"}

out = os.path.join(ROOT, "build", "DeadHours-windows.zip")
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    for name, folder in FILES.items():
        z.write(os.path.join(ROOT, folder, name), name)
print(out)
