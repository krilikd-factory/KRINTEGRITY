# 🔒 Security policy · Безопасность

[🇬🇧 English](#-english) · [🇷🇺 Русский](#-русский)

## 🇬🇧 English

KRINTEGRITY runs as root on the phone and controls key attestation, the keystore and the device
properties that Play Integrity reads. A flaw that lets an app, a file, a module or a setting
reach root or another app's data through KRINTEGRITY (its data directory, its WebUI, a bundled
backend's socket or daemon), that forges an attestation for an untrusted caller, or that leaks
private data from the phone, is a vulnerability.

**How to report.** Privately, on this repository's **Security** tab → **Report a vulnerability**
([direct link](https://github.com/krilikd-factory/KRINTEGRITY/security/advisories/new)). Only the
maintainer sees the report. Describe what can be done, on which KRINTEGRITY version, root manager
and phone, and the steps to reproduce it.

- Do not open a public issue and do not post details in the Telegram group.
- Do not attach logs or reports to the advisory unless they are needed; if they are, send them to
  [@KRILIKD_AI](https://t.me/KRILIKD_AI) privately and give the log number in the report.
- If the **Report a vulnerability** button is missing, open a public issue titled
  "Security contact request" **without any details**; the maintainer will answer with a private
  way to talk.

**Supported versions.** The latest release and the current test build. Fixes go into the next
test build and the next release; older releases are not patched.

**What happens next.** You get an answer as soon as the report is read. A confirmed problem is
fixed first, then described in the release notes, with credit if you want it.

The other KRILIKD projects have their own Security tabs:
[KRILIKD Kernel](https://github.com/krilikd-factory/KRILIKD-KERNEL/security) ·
[KriZygisk](https://github.com/krilikd-factory/KriZygisk/security) ·
[AutoSystemBoost](https://github.com/krilikd-factory/AutoSystemBoost/security) ·
[KriSUSFS](https://github.com/krilikd-factory/KriSUSFS/security).

## 🇷🇺 Русский

KRINTEGRITY работает на телефоне с правами root и управляет аттестацией ключей, keystore и
свойствами устройства, которые читает Play Integrity. Уязвимость — это ошибка, через которую
приложение, файл, модуль или настройка получает root или доступ к чужим данным через KRINTEGRITY
(его папку данных, WebUI, сокет или демон встроенного бэкенда), через которую подделывается
аттестация для недоверенного вызывающего, или через которую утекают личные данные с телефона.

**Как сообщить.** Приватно: вкладка **Security** этого репозитория → **Report a vulnerability**
([прямая ссылка](https://github.com/krilikd-factory/KRINTEGRITY/security/advisories/new)). Отчёт
видит только разработчик. Опишите, что можно сделать, на какой версии KRINTEGRITY, root-менеджере
и телефоне, и шаги для повторения.

- Не открывайте публичную задачу и не пишите подробности в группе Telegram.
- Логи и отчёты прикладывайте, только если без них никак; тогда отправьте их боту
  [@KRILIKD_AI](https://t.me/KRILIKD_AI) в личку и укажите в отчёте номер лога.
- Если кнопки **Report a vulnerability** нет, откройте публичную задачу с заголовком
  «Security contact request» **без подробностей** — разработчик ответит и предложит приватный канал.

**Поддерживаемые версии.** Последний релиз и текущая тестовая сборка; старые релизы не правятся.

**Что дальше.** Ответ придёт, как только отчёт прочитан. Подтверждённая проблема сначала
исправляется, потом описывается в заметках к выпуску — с упоминанием автора, если он этого хочет.
