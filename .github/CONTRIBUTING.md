# 🛠️ Contributing · Как прислать правку

[🇬🇧 English](#-english) · [🇷🇺 Русский](#-русский)

## 🇬🇧 English

**Before you start.** For anything larger than a typo, open an
[issue](https://github.com/krilikd-factory/KRINTEGRITY/issues/new/choose) or write in the
[Offers topic](https://t.me/KRILIKD/51) first, so the change fits the project's plan. Bugs follow
[SUPPORT.md](SUPPORT.md): if a log is needed it goes to the bot privately, the issue cites its number.

**A pull request.**

- One topic per pull request; target `main`.
- Describe what changes for the user and how you checked it on a phone (model, firmware, root
  manager, keystore engine), or say that it was not run on a phone.
- KRINTEGRITY changes only what it can prove: check that a file, symbol or command exists before
  using it, fall back to the documented path when it does not, and report *unknown* instead of
  guessing. Keybox and PIF must use **real** data (the catalog, autopif) — never a fabricated
  fingerprint or keybox.
- Keep one owner per surface: KRINTEGRITY is the single writer of attestation properties, and
  exactly one keystore engine is active at a time. Do not add a second writer.
- When you change a feature, update its counterparts: the English and Russian READMEs, the WebUI
  texts in both locales (RU, EN), and `CHANGELOG.md`. A version bump touches `module.prop`
  (`version` + `versionCode`) and `CHANGELOG.md` together.
- Never add serial numbers, IMEI, account data, network identifiers or device logs to the repository.
- Attribution: every commit is authored **and** committed as `krilikd`; no `Co-Authored-By`,
  `Signed-off-by` or tool/model names anywhere. Bot pull requests are not merged with the button —
  the change is re-applied as krilikd's own commit.

**Checks.** Run from the repository root:

```sh
for f in $(git ls-files '*.sh'); do sh -n "$f" || echo "FAIL $f"; done
node --check webroot/app.js && node --check webroot/kernelsu.js
```

**Language.** Code, comments and commit messages in English; user texts in English and Russian.

**License.** Contributions are accepted under the project's license, GPL-3.0 ([LICENSE](../LICENSE)).
Bundled backends keep their own licenses — see [THIRD_PARTY_NOTICES.md](../THIRD_PARTY_NOTICES.md).

## 🇷🇺 Русский

**Прежде чем начать.** Для всего, что больше опечатки, сначала откройте
[задачу](https://github.com/krilikd-factory/KRINTEGRITY/issues/new/choose) или напишите в тему
[Offers/Предложения](https://t.me/KRILIKD/51), чтобы правка совпала с планом проекта. Ошибки — по
[SUPPORT.md](SUPPORT.md): если нужен лог, он идёт боту в личку, в задаче — его номер.

**Pull request.**

- Одна тема на один pull request, в ветку `main`.
- Опишите, что меняется для пользователя и как вы проверили это на телефоне (модель, прошивка,
  root-менеджер, keystore-движок), или что на телефоне не запускалось.
- KRINTEGRITY меняет только то, что может доказать: проверяйте наличие файла/символа/команды
  перед использованием, честно падайте в документированный путь, сообщайте *unknown* вместо
  догадки. Keybox и PIF используют **реальные** данные (каталог, autopif) — без выдуманных
  fingerprint'ов и keybox.
- Один владелец на поверхность: KRINTEGRITY — единственный писатель свойств аттестации, и активен
  ровно один keystore-движок. Не добавляйте второго писателя.
- Меняя функцию, обновляйте её спутников: README (EN/RU), тексты WebUI (RU/EN), `CHANGELOG.md`.
  Смена версии трогает `module.prop` (`version` + `versionCode`) и `CHANGELOG.md` вместе.
- Никогда не добавляйте в репозиторий серийники, IMEI, данные аккаунтов, идентификаторы сети или
  логи устройства.
- Авторство: каждый коммит — и автор, и коммиттер `krilikd`; без `Co-Authored-By`, `Signed-off-by`
  и имён инструментов/моделей. PR ботов не сливаются кнопкой — изменение переносится своим
  коммитом krilikd.

**Лицензия.** Вклад принимается под лицензией проекта — GPL-3.0 ([LICENSE](../LICENSE)).
