"""Personal outbound wake calls. Python stdlib only; never calls an arbitrary To.
No provider request is made until BARBOS_CALLS_ENABLED=1 and a job is due.
"""
import base64
import dataclasses
import datetime as dt
import hashlib
import hmac
import json
import os
from pathlib import Path
import re
import secrets
import sqlite3
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib import parse, request, error
import uuid
import xml.etree.ElementTree as ET


class Problem(Exception):
    def __init__(self, message, status=400):
        super().__init__(message)
        self.status = status


@dataclasses.dataclass
class Config:
    sid: str = ""
    auth: str = ""
    from_number: str = ""
    own_number: str = ""
    public_url: str = ""
    api_token: str = ""
    enabled: bool = False
    speech: bool = False
    daily_limit: int = 5
    max_repeats: int = 2
    voice: str = "Polly.Tatyana"

    @classmethod
    def environment(cls):
        return cls(sid=os.getenv("TWILIO_ACCOUNT_SID", ""), auth=os.getenv("TWILIO_AUTH_TOKEN", ""),
                   from_number=os.getenv("TWILIO_FROM_NUMBER", ""), own_number=os.getenv("BARBOS_OWN_PHONE", ""),
                   public_url=os.getenv("BARBOS_PUBLIC_URL", "").rstrip("/"), api_token=os.getenv("BARBOS_PHONE_API_TOKEN", ""),
                   enabled=os.getenv("BARBOS_CALLS_ENABLED", "0") == "1", speech=os.getenv("BARBOS_PHONE_SPEECH", "0") == "1",
                   daily_limit=max(1, min(20, int(os.getenv("BARBOS_DAILY_CALL_LIMIT", "5")))),
                   max_repeats=max(0, min(3, int(os.getenv("BARBOS_MAX_SNOOZES", "2")))))

    def ready(self):
        parsed = parse.urlsplit(self.public_url)
        return bool(re.fullmatch(r"AC[0-9a-fA-F]{32}", self.sid) and self.auth
                    and re.fullmatch(r"\+[1-9][0-9]{7,14}", self.own_number)
                    and re.fullmatch(r"\+[1-9][0-9]{7,14}", self.from_number)
                    and parsed.scheme == "https" and parsed.hostname and parsed.path in ("", "/") and not parsed.username and not parsed.query and not parsed.fragment
                    and len(self.api_token) >= 32)


def signature_valid(token, url, form, signature):
    if not token or not signature:
        return False
    message = url
    for key in sorted(form):
        # Twilio's documented form signing sorts values as well as keys.
        for value in sorted(set(form[key])):
            message += key + value
    expected = base64.b64encode(hmac.new(token.encode(), message.encode(), hashlib.sha1).digest()).decode()
    return hmac.compare_digest(expected, signature)


def xml(response):
    return ET.tostring(response, encoding="utf-8", xml_declaration=True)


def say(parent, text, config):
    node = ET.SubElement(parent, "Say", voice=config.voice, language="ru-RU")
    node.text = text


def ending(text, config):
    root = ET.Element("Response"); say(root, text, config); ET.SubElement(root, "Hangup")
    return xml(root)


class Service:
    def __init__(self, config, db_path, provider=None):
        self.config = config
        self.lock = threading.RLock()
        Path(db_path).parent.mkdir(parents=True, exist_ok=True)
        self.db = sqlite3.connect(db_path, check_same_thread=False)
        self.db.row_factory = sqlite3.Row
        self.db.execute("PRAGMA journal_mode=WAL")
        self.db.execute("""CREATE TABLE IF NOT EXISTS jobs (
            id TEXT PRIMARY KEY, root_id TEXT NOT NULL, due REAL NOT NULL, title TEXT NOT NULL,
            brief TEXT NOT NULL, state TEXT NOT NULL, repeats INTEGER NOT NULL DEFAULT 0,
            sid TEXT, decision TEXT NOT NULL DEFAULT '', created REAL NOT NULL, attempted REAL, detail TEXT NOT NULL DEFAULT '')""")
        # A crash between sending and receiving an external response is not retried.
        self.db.execute("UPDATE jobs SET state='unknown', detail='Сервис перезапущен во время запроса: проверь журнал Twilio' WHERE state='dispatching'")
        self.db.execute("CREATE TABLE IF NOT EXISTS settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)")
        self.db.commit()
        try:
            os.chmod(db_path, 0o600)
        except OSError:
            pass
        self.provider = provider or self.twilio_create

    def close(self):
        self.db.close()

    def public_job(self, row):
        return {key: row[key] for key in ("id", "due", "title", "state", "decision", "repeats", "sid", "detail")}

    def jobs(self):
        with self.lock:
            return [self.public_job(r) for r in self.db.execute("SELECT * FROM jobs ORDER BY created DESC LIMIT 100")]

    def enabled(self):
        with self.lock:
            paused = self.db.execute("SELECT value FROM settings WHERE key='paused'").fetchone()
            return self.config.enabled and not (paused and paused[0] == "1")

    def permission(self, value):
        if not isinstance(value, bool):
            raise Problem("enabled должен быть true или false")
        with self.lock:
            if value and (not self.config.enabled or not self.config.ready()):
                raise Problem("Сначала настрой сервер и BARBOS_CALLS_ENABLED=1", 409)
            self.db.execute("INSERT OR REPLACE INTO settings(key,value) VALUES('paused',?)", ("0" if value else "1",))
            if not value:
                self.db.execute("UPDATE jobs SET state='canceled',detail='Отключено пользователем' WHERE state='scheduled'")
            self.db.commit()
        return {"ok": True, "enabled":self.enabled()}

    def health(self):
        return {"ok": True, "configured": self.config.ready(), "enabled": self.enabled(),
                "own_number": "…" + self.config.own_number[-4:] if self.config.own_number else "не задан",
                "daily_limit": self.config.daily_limit, "speech": self.config.speech,
                "message": "Конфигурация проверена локально. Доставка на телефон ещё требует тестового звонка."}

    def schedule(self, payload, now=None):
        now = time.time() if now is None else now
        if not self.enabled() or not self.config.ready():
            raise Problem("Звонки выключены или сервер не настроен. Проверь env и Twilio.", 409)
        if set(payload) - {"id", "due", "title", "brief"}:
            raise Problem("Нельзя задавать другой номер или произвольные параметры вызова")
        identifier = payload.get("id", "")
        try:
            uuid.UUID(identifier)
            due = float(payload["due"])
        except (ValueError, TypeError, KeyError, OverflowError):
            raise Problem("Нужны UUID и время due в Unix-секундах")
        if not now - 5 <= due <= now + 366 * 86400:
            raise Problem("Укажи будущее время не дальше года")
        title = payload.get("title", "Барбос: пора вставать")
        brief = payload.get("brief", "")
        if not isinstance(title, str) or not isinstance(brief, str) or not 1 <= len(title) <= 160 or len(brief) > 1000:
            raise Problem("Слишком длинный или пустой текст звонка")
        with self.lock:
            prior = self.db.execute("SELECT * FROM jobs WHERE id=?", (identifier,)).fetchone()
            if prior:
                return self.public_job(prior)
            self.db.execute("INSERT INTO jobs(id,root_id,due,title,brief,state,created) VALUES(?,?,?,?,?,'scheduled',?)",
                            (identifier, identifier, max(now, due), title, brief, now))
            self.db.commit()
            return self.public_job(self.db.execute("SELECT * FROM jobs WHERE id=?", (identifier,)).fetchone())

    def cancel(self, identifier):
        with self.lock:
            row = self.db.execute("SELECT * FROM jobs WHERE id=?", (identifier,)).fetchone()
            if not row:
                raise Problem("Запись не найдена", 404)
            if row["state"] != "scheduled":
                raise Problem("Вызов уже передан провайдеру или завершён. Проверь статус; этот запрос не завершает текущий разговор.", 409)
            self.db.execute("UPDATE jobs SET state='canceled' WHERE id=?", (identifier,)); self.db.commit()
            return {"ok": True}

    def run_due(self, now=None):
        now = time.time() if now is None else now
        with self.lock:
            rows = self.db.execute("SELECT * FROM jobs WHERE state='scheduled' AND due<=? ORDER BY due", (now,)).fetchall()
        for row in rows:
            with self.lock:
                current = self.db.execute("SELECT state FROM jobs WHERE id=?", (row["id"],)).fetchone()
                if current[0] != "scheduled":
                    continue
                if now - row["due"] > 120:
                    self.db.execute("UPDATE jobs SET state='missed',detail='Сервис не работал в нужное время' WHERE id=?", (row["id"],)); self.db.commit(); continue
                if not self.enabled() or not self.config.ready():
                    self.db.execute("UPDATE jobs SET state='blocked',detail='Звонки выключены или настройки неполны' WHERE id=?", (row["id"],)); self.db.commit(); continue
                day = dt.datetime.fromtimestamp(now, dt.timezone(dt.timedelta(hours=5))).replace(hour=0, minute=0, second=0, microsecond=0).timestamp()
                count = self.db.execute("SELECT count(*) FROM jobs WHERE attempted>=?", (day,)).fetchone()[0]
                recent = self.db.execute("SELECT count(*) FROM jobs WHERE attempted>?", (now - 30,)).fetchone()[0]
                if count >= self.config.daily_limit or recent:
                    self.db.execute("UPDATE jobs SET state='blocked',detail='Достигнут дневной лимит или интервал между вызовами меньше 30 секунд' WHERE id=?", (row["id"],)); self.db.commit(); continue
                changed = self.db.execute("UPDATE jobs SET state='dispatching',attempted=? WHERE id=? AND state='scheduled'", (now, row["id"])).rowcount
                self.db.commit()
                if not changed:
                    continue
            try:
                result = self.provider(dict(row))
                sid = result.get("sid", "")
                if not re.fullmatch(r"CA[0-9a-fA-F]{32}", sid):
                    raise Problem("Twilio не подтвердил Call SID", 502)
                status = result.get("status", "queued")
                with self.lock:
                    self.db.execute("UPDATE jobs SET sid=COALESCE(sid,?),state=CASE WHEN state='dispatching' THEN ? ELSE state END,detail='' WHERE id=?", (sid, status, row["id"])); self.db.commit()
            except Problem as exc:
                with self.lock:
                    self.db.execute("UPDATE jobs SET state='failed',detail=? WHERE id=?", (str(exc), row["id"])); self.db.commit()
            except Exception:
                with self.lock:
                    self.db.execute("UPDATE jobs SET state='unknown',detail='Ответ провайдера не получен. Проверь Twilio перед повтором: автоматического повтора нет.' WHERE id=?", (row["id"],)); self.db.commit()

    def twilio_create(self, job):
        cfg = self.config
        values = {"To": cfg.own_number, "From": cfg.from_number,
                  "Url": cfg.public_url + "/twilio/answer/" + job["id"], "Method": "POST",
                  "StatusCallback": cfg.public_url + "/twilio/status/" + job["id"],
                  "StatusCallbackMethod": "POST", "StatusCallbackEvent": "completed", "Timeout": "25", "TimeLimit": "90"}
        endpoint = "https://api.twilio.com/2010-04-01/Accounts/" + cfg.sid + "/Calls.json"
        req = request.Request(endpoint, data=parse.urlencode(values).encode(), method="POST")
        req.add_header("Authorization", "Basic " + base64.b64encode((cfg.sid + ":" + cfg.auth).encode()).decode())
        req.add_header("Content-Type", "application/x-www-form-urlencoded")
        try:
            with request.urlopen(req, timeout=20) as response:
                return json.load(response)
        except error.HTTPError as exc:
            code = ""
            try:
                code = str(json.loads(exc.read(8192)).get("code", ""))
            except Exception:
                pass
            raise Problem("Twilio отклонил запрос (HTTP " + str(exc.code) + ", код " + code + "). Проверь баланс, исходящий номер, Verified Caller IDs и Voice Geo Permissions.", 502)

    def callback(self, route, identifier, form):
        with self.lock:
            row = self.db.execute("SELECT * FROM jobs WHERE id=?", (identifier,)).fetchone()
            if not row:
                raise Problem("Неизвестный вызов", 404)
            sid = form.get("CallSid", [""])[0]
            if not re.fullmatch(r"CA[0-9a-fA-F]{32}", sid) or row["sid"] and row["sid"] != sid:
                raise Problem("Несовпадающий Call SID", 403)
            if form.get("To", [""])[0] != self.config.own_number:
                raise Problem("Несовпадающий номер", 403)
            if row["sid"] is None:
                self.db.execute("UPDATE jobs SET sid=? WHERE id=?", (sid, identifier)); self.db.commit()
            if route == "status":
                status = form.get("CallStatus", [""])[0]
                if status in {"completed", "busy", "failed", "no-answer", "canceled"}:
                    self.db.execute("UPDATE jobs SET state=? WHERE id=?", (status, identifier)); self.db.commit()
                return b""
            if row["attempted"] is None or time.time() - row["attempted"] > 600:
                return ending("Срок этого вызова истёк. Повтор не назначен.", self.config)
            if not self.enabled():
                return ending("Звонки Барбоса сейчас отключены.", self.config)
            if row["state"] in {"canceled", "missed", "blocked", "failed"}:
                return ending("Этот будильник уже отменён или завершён.", self.config)
            if route == "answer":
                if row["decision"]:
                    return ending("Этот вызов уже обработан.", self.config)
                root = ET.Element("Response")
                attributes = {"input": "dtmf speech" if self.config.speech else "dtmf", "numDigits": "1", "timeout": "8", "actionOnEmptyResult": "true", "method": "POST", "action": self.config.public_url + "/twilio/decision/" + identifier}
                if self.config.speech:
                    attributes.update(language="ru-RU", speechTimeout="auto", hints="ещё пять минут, я встал")
                gather = ET.SubElement(root, "Gather", **attributes)
                current = dt.datetime.now(dt.timezone(dt.timedelta(hours=5))).strftime("%H:%M")
                prompt = "Арс, это Барбос. Сейчас " + current + ". " + row["title"] + ". " + (row["brief"] if len(row["brief"]) <= 350 else row["brief"][:350] + ". Остальные планы посмотри в Барбосе")
                prompt += ". Нажми 1, чтобы я позвонил через пять минут, или 2, если уже встал."
                if self.config.speech:
                    prompt += " Можно сказать: ещё пять минут или я встал."
                say(gather, prompt, self.config); ET.SubElement(root, "Hangup")
                self.db.execute("UPDATE jobs SET state='in-progress' WHERE id=? AND state NOT IN ('completed','busy','failed','no-answer','canceled')", (identifier,)); self.db.commit()
                return xml(root)
            if route != "decision":
                raise Problem("Неизвестный webhook", 404)
            if row["decision"]:
                return ending("Ответ уже принят.", self.config)
            digits = form.get("Digits", [""])[0]
            speech = form.get("SpeechResult", [""])[0].lower().replace("ё", "е")
            normalized = re.sub(r"[^а-яa-z0-9 ]", " ", speech)
            normalized = " ".join(normalized.split())
            snooze_words = {"еще пять минут", "дай еще пять минут", "еще 5 минут", "дай еще 5 минут", "пять минут", "5 минут", "один", "1"}
            awake_words = {"я встал", "я встала", "уже встал", "уже встала", "встал", "встала", "отмена", "не звони", "два", "2"}
            decision = "snooze" if digits == "1" or normalized in snooze_words else "awake" if digits == "2" or normalized in awake_words else "none"
            if decision == "snooze" and row["repeats"] >= self.config.max_repeats:
                decision = "limit"
            self.db.execute("UPDATE jobs SET decision=? WHERE id=? AND decision=''", (decision, identifier))
            if decision == "snooze":
                now = time.time(); child = str(uuid.uuid4())
                self.db.execute("INSERT INTO jobs(id,root_id,due,title,brief,state,repeats,created) VALUES(?,?,?,?,?,'scheduled',?,?)", (child, row["root_id"], now + 300, row["title"], row["brief"], row["repeats"] + 1, now))
            self.db.commit()
            message = {"snooze":"Хорошо, позвоню через пять минут.", "awake":"Отлично. Хорошего дня, Арс!", "limit":"Лимит повторных звонков исчерпан. Пора вставать.", "none":"Ответ не распознан. Завершаю звонок; повтор автоматически не назначен."}[decision]
            return ending(message, self.config)


class Handler(BaseHTTPRequestHandler):
    server_version = "BarbosPhone/0.7"
    def log_message(self, *args):
        pass  # No tokens, telephone numbers or webhook bodies in access logs.

    def send(self, status, body, content_type="application/json"):
        if not isinstance(body, bytes):
            body = json.dumps(body, ensure_ascii=False).encode()
        self.send_response(status); self.send_header("Content-Type", content_type); self.send_header("Content-Length", str(len(body))); self.send_header("Cache-Control", "no-store"); self.end_headers(); self.wfile.write(body)

    def token_ok(self):
        expected = self.server.service.config.api_token
        return len(expected) >= 32 and hmac.compare_digest(self.headers.get("Authorization", ""), "Bearer " + expected)

    def do_GET(self):
        if self.path == "/healthz":
            self.send(200, {"ok": True}); return
        if not self.token_ok():
            self.send(401, {"error":"Нужен токен сервиса"}); return
        if self.path == "/api/health":
            self.send(200, self.server.service.health())
        elif self.path == "/api/alarms":
            self.send(200, {"jobs":self.server.service.jobs()})
        else:
            self.send(404, {"error":"Не найдено"})

    def do_POST(self):
        try:
            length = int(self.headers.get("Content-Length", "0"))
            if length <= 0 or length > 65536:
                raise Problem("Некорректный размер запроса", 413)
            body = self.rfile.read(length)
            match = re.fullmatch(r"/twilio/(answer|decision|status)/([0-9a-f-]{36})", self.path)
            if match:
                if self.headers.get("Content-Type", "").split(";")[0] != "application/x-www-form-urlencoded":
                    raise Problem("Нужна form-encoded подпись Twilio", 415)
                form = parse.parse_qs(body.decode(), keep_blank_values=True)
                cfg = self.server.service.config
                if not signature_valid(cfg.auth, cfg.public_url + self.path, form, self.headers.get("X-Twilio-Signature", "")):
                    raise Problem("Неверная подпись Twilio", 403)
                response = self.server.service.callback(match[1], match[2], form)
                self.send(200, response, "application/xml"); return
            if not self.token_ok():
                raise Problem("Нужен токен сервиса", 401)
            if self.path == "/api/permission":
                payload = json.loads(body)
                if not isinstance(payload, dict):
                    raise Problem("Нужен JSON-объект")
                self.send(200, self.server.service.permission(payload.get("enabled"))); return
            if self.path == "/api/alarms":
                payload = json.loads(body)
                if not isinstance(payload, dict):
                    raise Problem("Нужен JSON-объект")
                result = self.server.service.schedule(payload); self.send(201, result); return
            match = re.fullmatch(r"/api/alarms/([0-9a-f-]{36})/cancel", self.path)
            if match:
                self.send(200, self.server.service.cancel(match[1])); return
            raise Problem("Не найдено", 404)
        except Problem as exc:
            self.send(exc.status, {"error":str(exc)})
        except (ValueError, UnicodeError, json.JSONDecodeError):
            self.send(400, {"error":"Некорректный запрос"})
        except Exception:
            self.send(500, {"error":"Внутренняя ошибка сервиса. Проверь состояние задания перед повтором."})


def load_env(path):
    if not path:
        return
    for line in Path(path).expanduser().read_text().splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        key, separator, value = line.partition("=")
        if not separator or not (key.startswith("BARBOS_") or key.startswith("TWILIO_") or key == "PORT"):
            raise SystemExit("Некорректный параметр в конфигурации")
        value = value.strip()
        if len(value) >= 2 and value[0] == value[-1] and value[0] in "\"'":
            value = value[1:-1]
        os.environ[key.strip()] = value


def main():
    import argparse
    parser = argparse.ArgumentParser()
    parser.add_argument("--config")
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    os.umask(0o077)
    load_env(args.config)
    try:
        cfg = Config.environment()
    except ValueError:
        raise SystemExit("Лимиты, повторы и PORT должны быть корректными числами; проверь конфигурацию")
    if args.check:
        print(json.dumps({"configured":cfg.ready(), "enabled":cfg.enabled}, ensure_ascii=False))
        return
    if len(cfg.api_token) < 32:
        raise SystemExit("Задай BARBOS_PHONE_API_TOKEN длиной не меньше 32 символов")
    db = os.getenv("BARBOS_PHONE_DB", str(Path.home() / "Library/Application Support/Barbos/phone/jobs.sqlite"))
    service = Service(cfg, db)
    server = ThreadingHTTPServer((os.getenv("BARBOS_PHONE_BIND", "127.0.0.1"), int(os.getenv("PORT", "8791"))), Handler)
    server.service = service
    stop = threading.Event()
    def worker():
        while not stop.wait(1):
            try:
                service.run_due()
            except Exception:
                print("Ошибка планировщика: проверь локальный статус заданий", flush=True)
    thread = threading.Thread(target=worker, daemon=True); thread.start()
    print("Barbos Phone запущен. Реальные звонки " + ("РАЗРЕШЕНЫ" if service.enabled() else "ВЫКЛЮЧЕНЫ") + ".", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        stop.set(); server.server_close(); thread.join(timeout=25); service.close()

if __name__ == "__main__":
    main()
