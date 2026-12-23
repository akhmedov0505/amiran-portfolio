from pathlib import Path
import os
import secrets

os.umask(0o077)
folder = Path.home() / "Library/Application Support/Barbos/phone"
folder.mkdir(parents=True, exist_ok=True)
file = folder / ".env"
if not file.exists():
    template = Path(__file__).with_name(".env.example").read_text()
    file.write_text(template.replace("BARBOS_PHONE_API_TOKEN=", "BARBOS_PHONE_API_TOKEN=" + secrets.token_urlsafe(32), 1))
    os.chmod(file, 0o600)
    print("Создана конфигурация. Реальные звонки выключены.")
else:
    print("Открывается существующая конфигурация; данные сохранены.")
print(file)
