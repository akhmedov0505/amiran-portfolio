import importlib.util
from pathlib import Path
import types
import unittest
from unittest.mock import AsyncMock, MagicMock, patch

spec = importlib.util.spec_from_file_location("barbos_bridge", Path(__file__).resolve().parents[1] / "Telegram/bridge.py")
bridge = importlib.util.module_from_spec(spec)
spec.loader.exec_module(bridge)

class User:
    bot = False
    deleted = False

class TelegramContractTests(unittest.IsolatedAsyncioTestCase):
    def setUp(self):
        self.client = MagicMock()
        self.client.connect = AsyncMock()
        self.client.disconnect = AsyncMock()
        self.client.is_user_authorized = AsyncMock(return_value=True)
        self.client.get_entity = AsyncMock(return_value=User())
        self.client.send_message = AsyncMock(return_value=types.SimpleNamespace(id=123))
        self.client.session.save.return_value = "test-only-session"
        error_names = ["FloodWaitError", "PhoneCodeInvalidError", "PhoneCodeExpiredError", "PasswordHashInvalidError", "SessionPasswordNeededError"]
        errors = types.SimpleNamespace(**{name: type(name, (Exception,), {}) for name in error_names})
        self.modules = {
            "telethon": types.SimpleNamespace(TelegramClient=lambda *a, **kw:self.client, errors=errors),
            "telethon.sessions": types.SimpleNamespace(StringSession=lambda value:value),
            "telethon.tl.types": types.SimpleNamespace(User=User)
        }
        self.payload = {"api_id":"123", "api_hash":"a"*32, "session":"test-only-session", "action":"send", "recipient":"@example_user", "text":"Тест"}

    async def perform(self, **changes):
        payload = dict(self.payload, **changes)
        with patch.dict("sys.modules", self.modules):
            return await bridge.perform(payload)

    async def test_confirmed_send_only_after_server_reply(self):
        result = await self.perform()
        self.assertTrue(result["ok"])
        self.assertEqual(result["message_id"], 123)
        self.client.send_message.assert_awaited_once()
        self.client.disconnect.assert_awaited_once()

    async def test_saved_messages_targets_self(self):
        result = await self.perform(recipient="me")
        self.assertTrue(result["ok"])
        self.client.get_entity.assert_awaited_once_with("me")
        self.client.send_message.assert_awaited_once()

    async def test_unauthorized_never_sends(self):
        self.client.is_user_authorized.return_value = False
        self.assertFalse((await self.perform())["ok"])
        self.client.send_message.assert_not_awaited()

    async def test_no_channel_send(self):
        self.client.get_entity.return_value = object()
        self.assertFalse((await self.perform())["ok"])
        self.client.send_message.assert_not_awaited()

    async def test_no_bot_send(self):
        user = User(); user.bot = True
        self.client.get_entity.return_value = user
        self.assertFalse((await self.perform())["ok"])
        self.client.send_message.assert_not_awaited()

    async def test_unknown_names_not_guessed(self):
        self.assertFalse((await self.perform(recipient="Мама"))["ok"])
        self.client.get_entity.assert_not_awaited()
        self.client.send_message.assert_not_awaited()

    async def test_empty_text_not_sent(self):
        self.assertFalse((await self.perform(text="  "))["ok"])
        self.client.send_message.assert_not_awaited()

    async def test_failed_delivery_not_reported_as_success_or_retried(self):
        self.client.send_message.side_effect = OSError("sensitive data must not be exposed")
        result = await self.perform()
        self.assertFalse(result["ok"])
        self.assertNotIn("sensitive data", result["error"])
        self.client.send_message.assert_awaited_once()
        self.client.disconnect.assert_awaited_once()

    async def test_api_credentials_required_before_connection(self):
        self.assertFalse((await self.perform(api_hash=""))["ok"])
        self.client.connect.assert_not_awaited()

if __name__ == "__main__":
    unittest.main()
