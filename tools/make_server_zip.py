"""Builds build/<version>/DeadHours-windows.zip from the Windows game exported to build/, then removes the loose
exported files. Run after each export. The version is GAME_VERSION in scripts/network.gd."""
import os
import re
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FILES = {"DeadHours.exe": "build", "DeadHours.console.exe": "build", "start-server.bat": "tools",
         "server-instructions.txt": "tools"}

with open(os.path.join(ROOT, "scripts", "network.gd"), encoding="utf-8") as f:
    version = re.search(r'GAME_VERSION := "([^"]+)"', f.read()).group(1)
folder_out = os.path.join(ROOT, "build", version)
os.makedirs(folder_out, exist_ok=True)
out = os.path.join(folder_out, "DeadHours-windows.zip")
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    for name, folder in FILES.items():
        z.write(os.path.join(ROOT, folder, name), name)
for name, folder in FILES.items():
    if folder == "build":
        os.remove(os.path.join(ROOT, folder, name))
print(out)
