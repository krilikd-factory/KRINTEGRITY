#!/usr/bin/env python3
"""Post the KRINTEGRITY release to Telegram (a group, a forum topic, or a private
chat). Runs on the GitHub Actions runner, where the network is open — this is how
KRINTEGRITY publishes to Telegram, since the cloud build sandbox cannot.

The post is two messages: the banner image with the full caption and the GitHub
button (sendPhoto), then the flashable zip with a short caption (sendDocument).
Telegram only shows a large image through sendPhoto, not as a document preview, so
the banner must be its own photo message. When no banner is available the zip
carries the full caption and button on its own (the old single-message behaviour).

A Telegram error warns but never fails the workflow. Nothing is sent without a token.

usage: tg_send.py <zip> <version> [banner]
env:
  TG_TOKEN     bot token (required; from secrets.TELEGRAM_BOT_TOKEN)
  TG_CHAT      @group or numeric chat id (required)
  TG_TOPIC     forum topic id (optional; ignored by private chats)
  TG_BANNER    banner image path (optional; default docs/assets/social-preview.png)
  RELEASE_URL  GitHub release page (optional; shown as a button)
"""
import html
import json
import os
import subprocess
import sys
import time

CAP_LIMIT = 1024  # Telegram caption limit (visible characters)


def tg_send(method, field, path, token, chat, topic, caption, reply_markup):
    """Send one media message (sendPhoto/sendDocument) with retry. Returns
    (delivered, description). Transient failures (empty/garbled body, 5xx, 429,
    network blip) are retried with backoff; a clear 4xx (except 429) is final.
    Never raises — the build must not fail on a Telegram hiccup."""
    cmd = [
        "curl", "-sS", "--max-time", "300",
        "--form-string", "chat_id=" + chat,
        "--form-string", "parse_mode=HTML",
    ]
    if caption is not None:
        cmd += ["--form-string", "caption=" + caption]
    cmd += ["-F", field + "=@" + path]
    if topic:
        cmd += ["--form-string", "message_thread_id=" + topic]
    if reply_markup:
        cmd += ["--form-string", "reply_markup=" + reply_markup]
    cmd += ["https://api.telegram.org/bot" + token + "/" + method]

    resp = {}
    desc = "error"
    out = None
    for attempt in range(1, 5):
        try:
            out = subprocess.run(cmd, capture_output=True, text=True, timeout=360)
            resp = json.loads(out.stdout or "{}")
        except ValueError:
            resp = {}
            desc = "unreadable response: " + (out.stdout or out.stderr or "").strip()[:160] if out else "unreadable response"
        except Exception as e:  # noqa: BLE001 - network/timeout etc.; never fail the build
            resp = {}
            desc = "request error: " + str(e)
        else:
            if resp.get("ok"):
                return True, "ok"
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
            print("TG: %s attempt %d failed (%s); retry in %ds" % (method, attempt, desc, wait))
            time.sleep(wait)
    return False, desc


def main():
    if len(sys.argv) < 3:
        print("usage: tg_send.py <zip> <version> [banner]")
        return 0
    zippath, ver = sys.argv[1], sys.argv[2]
    banner = sys.argv[3] if len(sys.argv) > 3 else os.environ.get("TG_BANNER", "docs/assets/social-preview.png")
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
        "\u2B07\uFE0F <b>\u0421\u043a\u0430\u0447\u0430\u0442\u044c</b> \u2014 \u0444\u0430\u0439\u043b \u0432 \u044d\u0442\u043e\u043c \u043f\u043e\u0441\u0442\u0435 \u00b7 \u043a\u043d\u043e\u043f\u043a\u0430 \u043d\u0438\u0436\u0435 \u2014 \u0440\u0435\u043b\u0438\u0437 \u043d\u0430 GitHub."
    )
    if len(caption) > CAP_LIMIT:
        caption = caption[:CAP_LIMIT - 1] + "\u2026"

    short = "\U0001F4E6 <b>KRINTEGRITY " + v + "</b> \u2014 KernelSU \u00b7 APatch \u00b7 Magisk"

    kb = None
    if release_url:
        kb = json.dumps(
            {"inline_keyboard": [[{"text": "\U0001F680 \u0420\u0435\u043b\u0438\u0437 \u043d\u0430 GitHub", "url": release_url}]]},
            ensure_ascii=False, separators=(",", ":"),
        )

    where = chat + (" (topic " + topic + ")" if topic else "")

    # 1) The banner photo carries the full announcement (caption + button).
    photo_ok = False
    if banner and os.path.isfile(banner):
        photo_ok, pdesc = tg_send("sendPhoto", "photo", banner, token, chat, topic, caption, kb)
        if photo_ok:
            print("TG: banner delivered to", where)
        else:
            print("TG: banner not sent -", pdesc)
    else:
        print("TG: no banner at", banner, "- sending the zip with the full caption")

    # 2) The zip. If the banner carried the caption, the zip gets a short one;
    #    otherwise the zip carries the full caption and the button (old behaviour).
    if photo_ok:
        d_ok, ddesc = tg_send("sendDocument", "document", zippath, token, chat, topic, short, None)
    else:
        d_ok, ddesc = tg_send("sendDocument", "document", zippath, token, chat, topic, caption, kb)

    if d_ok:
        print("TG: delivered to", where)
    else:
        print("TG: not sent -", ddesc)
    return 0


if __name__ == "__main__":
    sys.exit(main())
