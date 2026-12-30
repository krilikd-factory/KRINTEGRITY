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
  TG_POST      caption file (optional; default docs/TELEGRAM_POST.html, "{ver}" = version)
"""
import html
import json
import os
import re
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
    # The words of the post live in docs/TELEGRAM_POST.html (Telegram HTML, "{ver}" is the
    # version), so a new release changes text, not code.
    post = os.environ.get("TG_POST", "docs/TELEGRAM_POST.html")
    try:
        with open(post, encoding="utf-8") as f:
            caption = f.read().strip().replace("{ver}", v)
    except OSError:
        print("TG: no post text at", post, "- short caption only")
        caption = "\U0001F511 <b>KRINTEGRITY " + v + "</b>"
    visible = len(html.unescape(re.sub(r"<[^>]+>", "", caption)).encode("utf-16-le")) // 2  # Telegram counts UTF-16 units
    if visible > CAP_LIMIT:
        print("TG: post text is %d characters, over the %d of a caption - short caption only" % (visible, CAP_LIMIT))
        caption = "\U0001F511 <b>KRINTEGRITY " + v + "</b>"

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
        # After a published release a lost post must be visible (TG_STRICT=1), not a green run.
        if os.environ.get("TG_STRICT", "") == "1":
            print("::error::the Telegram post was not delivered: " + ddesc)
            return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
