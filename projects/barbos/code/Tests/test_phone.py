import base64
import hashlib
import hmac
import importlib.util
import json
from pathlib import Path
import sys
import tempfile
import threading
import time
import unittest
from unittest.mock import Mock
from urllib import request, error, parse
import uuid
import xml.etree.ElementTree as ET

spec = importlib.util.spec_from_file_location("barbos_phone_service", Path(__file__).resolve().parents[1] / "Phone/service.py")
phone = importlib.util.module_from_spec(spec); sys.modules[spec.name] = phone; spec.loader.exec_module(phone)


def cfg():
    return phone.Config(sid="AC"+"1"*32, auth="test-auth-not-real", from_number="+12025550100", own_number="+998901234567", public_url="https://phone.example.com", api_token="local-test-token-"+"x"*32, enabled=True)


class PhoneTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.config = cfg()
        self.provider = Mock(return_value={"sid":"CA"+"2"*32,"status":"queued"})
        self.service = phone.Service(self.config, self.temp.name+"/jobs.sqlite", self.provider)
        self.now = time.time()

    def tearDown(self):
        self.service.close(); self.temp.cleanup()

    def job(self, due=None, **kwargs):
        return self.service.schedule(dict(id=str(uuid.uuid4()), due=self.now if due is None else due, title="Пора вставать", brief="Футбол в 17:00", **kwargs), now=self.now)

    def call_job(self):
        job = self.job(); self.service.run_due(now=self.now); return job

    def form(self, **values):
        form = {"CallSid":["CA"+"2"*32], "To":[self.config.own_number]}
        form.update({k:[v] for k,v in values.items()}); return form

    def test_future_job_does_not_dial_early(self):
        self.job(due=self.now+60); self.service.run_due(now=self.now); self.provider.assert_not_called()

    def test_due_job_calls_provider_once(self):
        self.job(); self.service.run_due(now=self.now); self.service.run_due(now=self.now+1)
        self.provider.assert_called_once(); self.assertEqual(self.service.jobs()[0]["state"], "queued")

    def test_disabled_service_never_dials(self):
        self.config.enabled = False
        with self.assertRaises(phone.Problem): self.job()
        self.provider.assert_not_called()

    def test_arbitrary_to_rejected(self):
        with self.assertRaises(phone.Problem): self.job(To="+18005551234")
        self.provider.assert_not_called()

    def test_own_number_format_required(self):
        self.config.own_number = "мама"
        self.assertFalse(self.config.ready())
        with self.assertRaises(phone.Problem): self.job()

    def test_public_https_required(self):
        self.config.public_url = "http://example.com"
        self.assertFalse(self.config.ready())

    def test_same_request_id_does_not_duplicate(self):
        payload = dict(id=str(uuid.uuid4()), due=self.now+5, title="Тест")
        a = self.service.schedule(payload,now=self.now); b = self.service.schedule(payload,now=self.now)
        self.assertEqual(a["id"],b["id"]); self.assertEqual(len(self.service.jobs()),1)

    def test_stale_alarm_not_dialed_after_sleep(self):
        self.job(); self.service.run_due(now=self.now+121)
        self.provider.assert_not_called(); self.assertEqual(self.service.jobs()[0]["state"],"missed")

    def test_future_cancel_prevents_call(self):
        job = self.job(); self.service.cancel(job["id"]); self.service.run_due(now=self.now)
        self.provider.assert_not_called()

    def test_cannot_report_queued_call_as_canceled(self):
        job = self.call_job()
        with self.assertRaises(phone.Problem): self.service.cancel(job["id"])

    def test_unknown_delivery_is_not_retried(self):
        self.provider.side_effect = TimeoutError()
        self.job(); self.service.run_due(now=self.now); self.service.run_due(now=self.now+1)
        self.provider.assert_called_once(); self.assertEqual(self.service.jobs()[0]["state"],"unknown")

    def test_no_success_without_provider_sid(self):
        self.provider.return_value = {"status":"queued"}
        self.job(); self.service.run_due(now=self.now)
        self.assertEqual(self.service.jobs()[0]["state"],"failed")

    def test_daily_call_limit(self):
        self.config.daily_limit = 1
        self.job(); self.job(due=self.now+60)
        self.service.run_due(now=self.now); self.service.run_due(now=self.now+60)
        self.provider.assert_called_once(); self.assertIn("blocked",[j["state"] for j in self.service.jobs()])

    def test_short_spacing_prevents_double_test_calls(self):
        self.job(); self.job(); self.service.run_due(now=self.now)
        self.provider.assert_called_once()

    def test_dtmf_snooze_only_once_for_retried_webhook(self):
        job = self.call_job()
        self.service.callback("decision",job["id"],self.form(Digits="1"))
        self.service.callback("decision",job["id"],self.form(Digits="1"))
        children = [j for j in self.service.jobs() if j["state"] == "scheduled"]
        self.assertEqual(len(children),1)
        self.assertTrue(299 <= children[0]["due"] - time.time() <= 301)

    def test_awake_does_not_create_repeat(self):
        job = self.call_job(); self.service.callback("decision",job["id"],self.form(Digits="2"))
        self.assertEqual(len(self.service.jobs()),1)
        self.assertEqual(self.service.jobs()[0]["decision"],"awake")

    def test_no_input_does_not_incur_another_call(self):
        job = self.call_job(); self.service.callback("decision",job["id"],self.form())
        self.assertEqual(len(self.service.jobs()),1)

    def test_negative_utterance_not_misread_as_awake_or_snooze(self):
        job = self.call_job(); self.service.callback("decision",job["id"],self.form(SpeechResult="я не встал"))
        self.assertEqual(self.service.jobs()[0]["decision"],"none")

    def test_explicit_speech_snooze(self):
        job = self.call_job(); self.service.callback("decision",job["id"],self.form(SpeechResult="Дай ещё пять минут"))
        self.assertEqual(len(self.service.jobs()),2)

    def test_stale_signed_callback_does_not_create_new_snooze(self):
        job = self.call_job()
        self.service.db.execute("UPDATE jobs SET attempted=? WHERE id=?",(time.time()-700,job["id"]))
        self.service.db.commit()
        self.service.callback("decision",job["id"],self.form(Digits="1"))
        self.assertEqual(len(self.service.jobs()),1)

    def test_repeat_limit(self):
        self.config.max_repeats = 0
        job = self.call_job(); self.service.callback("decision",job["id"],self.form(Digits="1"))
        self.assertEqual(len(self.service.jobs()),1)
        self.assertEqual(self.service.jobs()[0]["decision"],"limit")

    def test_webhook_cannot_target_another_call(self):
        job = self.call_job()
        with self.assertRaises(phone.Problem): self.service.callback("decision",job["id"],self.form(CallSid="CA"+"3"*32,Digits="1"))
        self.assertEqual(len(self.service.jobs()),1)

    def test_twiml_escapes_user_text_and_no_recording(self):
        job = self.service.schedule(dict(id=str(uuid.uuid4()),due=self.now,title="<Dial>bad</Dial>",brief="A & B"),now=self.now)
        self.service.run_due(now=self.now)
        xml = self.service.callback("answer",job["id"],self.form())
        root = ET.fromstring(xml)
        self.assertIsNone(root.find("Dial")); self.assertIsNone(root.find("Record"))
        self.assertEqual(root.find("Gather").attrib["input"],"dtmf")
        self.assertIn("<Dial>bad</Dial>", root.find("Gather/Say").text)

    def test_pause_cancels_scheduled_and_survives_restart(self):
        self.job(due=self.now+100); self.service.permission(False)
        self.assertEqual(self.service.jobs()[0]["state"],"canceled")
        self.assertFalse(self.service.health()["enabled"])
        db = self.temp.name+"/jobs.sqlite"; self.service.close(); self.service = phone.Service(self.config,db,self.provider)
        self.assertFalse(self.service.health()["enabled"])
        self.service.permission(True); self.assertTrue(self.service.health()["enabled"])

    def test_restart_does_not_redial_uncertain_request(self):
        job = self.job()
        self.service.db.execute("UPDATE jobs SET state='dispatching' WHERE id=?",(job["id"],)); self.service.db.commit()
        self.service.close(); self.service = phone.Service(self.config,self.temp.name+"/jobs.sqlite",self.provider)
        self.service.run_due(now=self.now)
        self.provider.assert_not_called(); self.assertEqual(self.service.jobs()[0]["state"],"unknown")

    def test_signature_matches_official_twilio_test_vector(self):
        # Published twilio-python request-validator fixture; no credentials involved.
        url = "https://mycompany.com/myapp.php?foo=1&bar=2"
        values = {"CallSid":["CA1234567890ABCDE"],"Digits":["1234"],"From":["+14158675309"],"To":["+18005551212"],"Caller":["+14158675309"]}
        self.assertTrue(phone.signature_valid("12345",url,values,"RSOYDt4T1cUTdK1PDd93/VVr8B8="))
        values["Digits"] = ["2"]
        self.assertFalse(phone.signature_valid("12345",url,values,"RSOYDt4T1cUTdK1PDd93/VVr8B8="))


class HTTPTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.config = cfg()
        self.provider = Mock(return_value={"sid":"CA"+"2"*32,"status":"queued"})
        self.service = phone.Service(self.config,self.temp.name+"/jobs.sqlite",self.provider)
        try:
            self.server = phone.ThreadingHTTPServer(("127.0.0.1",0),phone.Handler)
        except PermissionError:
            self.service.close(); self.temp.cleanup(); self.skipTest("Среда не разрешает локальный HTTP-порт")
        self.server.service = self.service
        self.thread = threading.Thread(target=self.server.serve_forever,daemon=True); self.thread.start()
        self.base = "http://127.0.0.1:"+str(self.server.server_port)

    def tearDown(self):
        if hasattr(self,"server"):
            self.server.shutdown(); self.server.server_close(); self.thread.join(); self.service.close(); self.temp.cleanup()

    def send(self,path,body=None,auth=True,headers=None):
        data = None if body is None else json.dumps(body).encode()
        req = request.Request(self.base+path,data=data)
        if auth: req.add_header("Authorization","Bearer "+self.config.api_token)
        if data: req.add_header("Content-Type","application/json")
        for key,value in (headers or {}).items(): req.add_header(key,value)
        with request.urlopen(req,timeout=3) as response: return response.status,json.load(response)

    def test_authenticated_schedule_and_real_http_list(self):
        status,job = self.send("/api/alarms",dict(id=str(uuid.uuid4()),due=time.time()+60,title="Тест"))
        self.assertEqual(status,201)
        self.assertEqual(self.send("/api/alarms")[1]["jobs"][0]["id"],job["id"])
        self.provider.assert_not_called()

    def test_unauthorized_api_refused(self):
        with self.assertRaises(error.HTTPError) as error_ctx: self.send("/api/health",auth=False)
        self.assertEqual(error_ctx.exception.code,401)

    def test_unsigned_twilio_callback_refused(self):
        job = self.service.schedule(dict(id=str(uuid.uuid4()),due=time.time(),title="Тест"))
        body = parse.urlencode({"CallSid":"CA"+"2"*32,"To":self.config.own_number,"Digits":"1"}).encode()
        req = request.Request(self.base+"/twilio/decision/"+job["id"],data=body,headers={"Content-Type":"application/x-www-form-urlencoded"})
        with self.assertRaises(error.HTTPError) as error_ctx: request.urlopen(req,timeout=3)
        self.assertEqual(error_ctx.exception.code,403); self.assertEqual(len(self.service.jobs()),1)

    def test_http_pause_cancels_future_job(self):
        self.send("/api/alarms",dict(id=str(uuid.uuid4()),due=time.time()+60,title="Тест"))
        self.send("/api/permission",dict(enabled=False))
        self.assertEqual(self.send("/api/alarms")[1]["jobs"][0]["state"],"canceled")

if __name__ == "__main__": unittest.main()
