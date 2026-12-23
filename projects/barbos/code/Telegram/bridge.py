"""Single-request Telegram user client. Credentials travel over stdin, never argv.
No ambient chat scraping, no bots, no persistent plaintext session files.
"""
import asyncio
import json
import re
import sys


def validate_recipient(value):
    if value == "me":
        return value
    if not isinstance(value, str) or not re.fullmatch(r"@[A-Za-z][A-Za-z0-9_]{3,31}", value):
        raise ValueError("Укажи точный @username получателя")
    return value


async def perform(payload):
    from telethon import TelegramClient, errors
    from telethon.sessions import StringSession

    api_id = int(payload.get("api_id", "0"))
    api_hash = payload.get("api_hash", "")
    if api_id <= 0 or not re.fullmatch(r"[0-9a-fA-F]{32}", api_hash):
        return {"ok": False, "error": "Укажи свои Telegram API ID и API hash в настройках"}
    client = TelegramClient(StringSession(payload.get("session", "")), api_id, api_hash,
                            device_model="Barbos Mac", system_version="macOS", app_version="0.3",
                            connection_retries=1, request_retries=1, timeout=15, flood_sleep_threshold=0)
    try:
        await client.connect()
        action = payload.get("action")
        if action == "request_code":
            phone = payload.get("phone", "")
            if not re.fullmatch(r"\+[0-9]{7,15}", phone):
                return {"ok": False, "error": "Номер должен начинаться с + и кода страны"}
            sent = await client.send_code_request(phone)
            return {"ok": True, "session": client.session.save(), "phone_code_hash": sent.phone_code_hash, "message": "Код запрошен. Проверь Telegram или способ доставки, выбранный Telegram."}
        if action == "sign_in":
            try:
                await client.sign_in(phone=payload["phone"], code=payload.get("code", ""), phone_code_hash=payload["phone_code_hash"])
            except errors.SessionPasswordNeededError:
                return {"ok": True, "needs_password": True, "session": client.session.save(), "message": "Нужен облачный пароль двухэтапной проверки Telegram"}
            me = await client.get_me()
            return {"ok": True, "authorized": True, "session": client.session.save(), "message": "Подключён Telegram: " + (me.first_name or "пользователь")}
        if action == "password":
            await client.sign_in(password=payload.get("password", ""))
            me = await client.get_me()
            return {"ok": True, "authorized": True, "session": client.session.save(), "message": "Подключён Telegram: " + (me.first_name or "пользователь")}
        authorized = await client.is_user_authorized()
        if not authorized:
            return {"ok": False, "error": "Telegram не подключён. Выполни вход в настройках Барбоса."}
        if action == "status":
            me = await client.get_me()
            return {"ok": True, "authorized": True, "message": "Подключён Telegram: " + (me.first_name or "пользователь")}
        if action == "logout":
            await client.log_out()
            return {"ok": True, "message": "Сессия Барбоса завершена в Telegram"}
        if action == "send":
            username = validate_recipient(payload.get("recipient"))
            text = payload.get("text", "")
            if not isinstance(text, str) or not text.strip() or len(text) > 4096:
                return {"ok": False, "error": "Текст должен содержать от 1 до 4096 символов"}
            entity = await client.get_entity(username)
            from telethon.tl.types import User
            if not isinstance(entity, User) or entity.bot or entity.deleted:
                return {"ok": False, "error": "Получатель должен быть существующим личным аккаунтом, не ботом или каналом"}
            message = await client.send_message(entity, text, parse_mode=None, link_preview=False)
            return {"ok": True, "message": "Отправлено " + username, "message_id": message.id}
        return {"ok": False, "error": "Неизвестная операция Telegram"}
    except errors.FloodWaitError as error:
        return {"ok": False, "error": "Telegram ограничил частоту запросов. Подожди " + str(error.seconds) + " секунд. Повторной отправки автоматически не будет."}
    except (errors.PhoneCodeInvalidError, errors.PhoneCodeExpiredError):
        return {"ok": False, "error": "Код неверный или истёк. Запроси новый код при необходимости."}
    except errors.PasswordHashInvalidError:
        return {"ok": False, "error": "Неверный облачный пароль Telegram"}
    except Exception as error:
        # Do not expose exception repr: it can contain user data or credentials.
        return {"ok": False, "error": "Ошибка Telegram: " + type(error).__name__ + ". Статус доставки может быть неизвестен; не повторяй отправку, не проверив чат."}
    finally:
        await client.disconnect()


def main():
    try:
        payload = json.loads(sys.stdin.readline())
        result = asyncio.run(asyncio.wait_for(perform(payload), timeout=45))
    except ModuleNotFoundError:
        result = {"ok": False, "error": "Не установлен Telethon. Запусти setup-telegram.sh из папки проекта."}
    except asyncio.TimeoutError:
        result = {"ok": False, "error": "Telegram не ответил за 45 секунд. Доставка не подтверждена: проверь чат перед повторной отправкой."}
    except Exception:
        result = {"ok": False, "error": "Не удалось выполнить запрос Telegram"}
    print(json.dumps(result, ensure_ascii=False), flush=True)


if __name__ == "__main__":
    main()
