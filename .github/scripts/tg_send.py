#!/usr/bin/env python3
"""Post the KRINTEGRITY flashable zip to Telegram (a group, a forum topic, or a
private chat). Runs on the GitHub Actions runner, where the network is open — this
is how KRINTEGRITY publishes to Telegram, since the cloud build sandbox cannot.

A Telegram error warns but never fails the workflow. Nothing is sent without a token.

usage: tg_send.py <zip> <version>
env:
  TG_TOKEN     bot token (required; from secrets.TELEGRAM_BOT_TOKEN)
  TG_CHAT      @group or numeric chat id (required)
  TG_TOPIC     forum topic id (optional; ignored by private chats)
  RELEASE_URL  GitHub release page (optional; shown as a button)
"""
import html
import json
import os
import subprocess
import sys
import time

CAP_LIMIT = 1024  # Telegram caption limit (visible characters)


def main():
    if len(sys.argv) < 3:
        print("usage: tg_send.py <zip> <version>")
        return 0
    zippath, ver = sys.argv[1], sys.argv[2]
    token = os.environ.get("TG_TOKEN", "").strip()
    chat = os.environ.get("TG_CHAT", "").strip()
    topic = os.environ.get("TG_TOPIC", "").strip()
    release_url = os.environ.get("RELEASE_URL", "").strip()

    if not token or not chat:
        print("TG: token or chat missing - nothing sent")
        return 0
    if not os.path.isfile(zippath):
        print("TG: zip not found:", zippath)
        return 0

    v = html.escape(ver)
    caption = (
        "\U0001F511 <b>KRINTEGRITY " + v + "</b> \u2014 \u043b\u043e\u0436\u0430 \u0430\u0442\u0442\u0435\u0441\u0442\u0430\u0446\u0438\u0438\n"
        "<i>\u041f\u0435\u0440\u0432\u044b\u0439 \u0440\u0435\u043b\u0438\u0437.</i> Play Integrity, \u0430\u043f\u043f\u0430\u0440\u0430\u0442\u043d\u0430\u044f keystore/TEE-\u0430\u0442\u0442\u0435\u0441\u0442\u0430\u0446\u0438\u044f \u0438 \u0441\u043a\u0440\u044b\u0442\u0438\u0435 \u0440\u0443\u0442\u0430 \u2014 <b>\u043e\u0434\u043d\u0438\u043c \u043c\u043e\u0434\u0443\u043b\u0435\u043c</b>. \u041e\u0441\u0432\u044f\u0442\u0438\u043b \u0443\u0441\u0442\u0440\u043e\u0439\u0441\u0442\u0432\u043e \u043e\u0434\u0438\u043d \u0440\u0430\u0437 \u2014 \u0434\u0430\u043b\u044c\u0448\u0435 DEVICE/STRONG \u0434\u0435\u0440\u0436\u0438\u0442\u0441\u044f \u0441\u0430\u043c. \u0410\u043d\u0430\u043b\u043e\u0433\u043e\u0432 \u043d\u0435\u0442.\n\n"
        "\u2699\uFE0F <b>\u0427\u0442\u043e \u0443\u043c\u0435\u0435\u0442</b>\n"
        "\U0001F3C5 <b>BASIC \u00b7 DEVICE \u00b7 STRONG</b> \u0438\u0437 \u043a\u043e\u0440\u043e\u0431\u043a\u0438\n"
        "\U0001F510 <b>KriKey</b> \u2014 \u0441\u043e\u0444\u0442-TEE + keystore-\u0434\u0432\u0438\u0436\u043e\u043a: STRONG \u0434\u0430\u0436\u0435 \u043f\u0440\u0438 \u0441\u043b\u043e\u043c\u0430\u043d\u043d\u043e\u043c \u0430\u043f\u043f\u0430\u0440\u0430\u0442\u043d\u043e\u043c TEE\n"
        "\U0001F5DD \u0416\u0438\u0432\u043e\u0439 <b>keybox</b> \u2014 \u0430\u0432\u0442\u043e-\u043f\u0440\u043e\u0432\u0435\u0440\u043a\u0430 \u0438 \u0437\u0430\u043c\u0435\u043d\u0430 AOSP / \u043e\u0442\u043e\u0437\u0432\u0430\u043d\u043d\u044b\u0445 / \u043f\u0440\u043e\u0441\u0440\u043e\u0447\u0435\u043d\u043d\u044b\u0445\n"
        "\U0001F4F1 <b>KriPIF</b> \u2014 \u043f\u0440\u043e\u0444\u0438\u043b\u0438 Pixel, \u0430\u0432\u0442\u043e-\u043e\u0431\u043d\u043e\u0432\u043b\u0435\u043d\u0438\u0435 \u043e\u0442\u043f\u0435\u0447\u0430\u0442\u043a\u0430\n"
        "\U0001FA79 <b>Security patch</b> \u2014 \u0441\u0438\u043d\u0445\u0440\u043e\u043d\u043d\u043e \u043f\u043e \u0432\u0441\u0435\u043c \u0441\u043b\u043e\u044f\u043c\n"
        "\U0001F9F9 \u0410\u0432\u0442\u043e-\u0447\u0438\u0441\u0442\u043a\u0430 \u043a\u043e\u043d\u0444\u043b\u0438\u043a\u0442\u0443\u044e\u0449\u0438\u0445 \u043c\u043e\u0434\u0443\u043b\u0435\u0439 \u043f\u0440\u0438 \u0443\u0441\u0442\u0430\u043d\u043e\u0432\u043a\u0435\n"
        "\U0001F50E \u0421\u0442\u0430\u0442\u0443\u0441 \u2014 \u043c\u0430\u0441\u043e\u043d\u0441\u043a\u0438\u0439 <b>WebUI</b> (RU / EN)\n\n"
        "<b>\U0001F4E5 \u0423\u0441\u0442\u0430\u043d\u043e\u0432\u043a\u0430:</b> KernelSU \u00b7 APatch \u00b7 Magisk \u2192 \u043f\u0435\u0440\u0435\u0437\u0430\u0433\u0440\u0443\u0437\u043a\u0430 \u2192 \u00ab\u041e\u0441\u0432\u044f\u0442\u0438\u0442\u044c \u0443\u0441\u0442\u0440\u043e\u0439\u0441\u0442\u0432\u043e\u00bb.\n"
        "\u2B07\uFE0F \u0424\u0430\u0439\u043b \u043f\u0440\u0438\u043a\u0440\u0435\u043f\u043b\u0451\u043d \u00b7 \u043a\u043d\u043e\u043f\u043a\u0430 \u043d\u0438\u0436\u0435 \u2014 \u0441\u0442\u0440\u0430\u043d\u0438\u0446\u0430 \u0440\u0435\u043b\u0438\u0437\u0430."
    )
    if len(caption) > CAP_LIMIT:
        caption = caption[:CAP_LIMIT - 1] + "\u2026"

    cmd = [
        "curl", "-sS", "--max-time", "300",
        "--form-string", "chat_id=" + chat,
        "--form-string", "parse_mode=HTML",
        "--form-string", "caption=" + caption,
        "-F", "document=@" + zippath,
    ]
    if topic:
        cmd += ["--form-string", "message_thread_id=" + topic]
    if release_url:
        kb = json.dumps(
            {"inline_keyboard": [[{"text": "\U0001F680 \u0420\u0435\u043b\u0438\u0437 \u043d\u0430 GitHub", "url": release_url}]]},
            ensure_ascii=False, separators=(",", ":"),
        )
        cmd += ["--form-string", "reply_markup=" + kb]
    cmd += ["https://api.telegram.org/bot" + token + "/sendDocument"]

    # Send with retry: transient failures (empty/garbled body, 5xx, 429, network blip) are retried
    # with backoff; a clear client error (4xx other than 429) is final. Never fails the build.
    resp = {}
    desc = "error"
    delivered = False
    for attempt in range(1, 5):
        try:
            out = subprocess.run(cmd, capture_output=True, text=True, timeout=360)
            resp = json.loads(out.stdout or "{}")
        except ValueError:
            resp = {}
            desc = "unreadable response: " + (out.stdout or out.stderr or "").strip()[:160]
        except Exception as e:  # noqa: BLE001 - network/timeout etc.; never fail the build
            resp = {}
            desc = "request error: " + str(e)
        else:
            if resp.get("ok"):
                delivered = True
                break
            desc = resp.get("description") or "error"
            code = resp.get("error_code")
            if isinstance(code, int) and 400 <= code < 500 and code != 429:
                break  # permanent (bad chat / forbidden / bad request): do not retry
        if attempt < 4:
            wait = attempt * 3  # 3s, 6s, 9s
            try:
                wait = max(wait, int(resp.get("parameters", {}).get("retry_after", 0)))
            except Exception:  # noqa: BLE001
                pass
            print("TG: attempt %d failed (%s); retry in %ds" % (attempt, desc, wait))
            time.sleep(wait)

    if delivered:
        where = chat + (" (topic " + topic + ")" if topic else "")
        print("TG: delivered to", where)
    else:
        print("TG: not sent -", desc)
    return 0


if __name__ == "__main__":
    sys.exit(main())
