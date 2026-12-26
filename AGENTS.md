# KRINTEGRITY — инструкции для ассистента

KRINTEGRITY — слой **аттестации** стека KRILIKD: Play Integrity, keystore/TEE-аттестация и
скрытие рута одним флешируемым модулем. Это control plane (на основе Specter), который
**вендорит и ведёт** свои движки внутри ЕДИНСТВЕННОГО модуля (true All-in-One): в менеджере
виден только `krintegrity`, без отдельных PIF/TEESimulator/TrickyStore. Отвечай владельцу по-русски.

Релизная ветка — `main`; перед работой сверься с `git log origin/main`. Рабочая ветка для
правок — та, что указана в задании; PR не создавать, пока владелец не попросит.

## Карта репозитория
- `customize.sh` — установщик монолита: вендорит движки внутрь модуля, удаляет старые
  модули-сиблинги (`tricky_store`/`teesim`/`TA_utl` и standalone PIF), раскладывает
  PIF-стеш в `modules/playintegrityfork` БЕЗ `module.prop` (чтобы менеджер его не показывал),
  гасит конфликты (`config/conflicts.txt`), сохраняет PIF-конфиг между переустановками.
- `lib/` — контракты: `keystore.sh` (движок teesim | trickystore | auto), `keybox.sh`
  (каталог/валидность/RKP), `pif_preferred.sh`, `constants.sh`, `common.sh`.
- `features/` — действия WebUI (keybox, pif, keybox_catalog, engine switch…).
- `krintegrity_backends/` — вендоренные движки, запускаются ИЗ самого модуля
  (не отдельные модули): `pif/` (его `zygisk/<abi>.so` хостится в корневом `zygisk/`;
  SELinux-правила движков слиты в корневой `sepolicy.rule`), `teesim/`, `trickystore/`.
- `webroot/` — масонский WebUI (`index.html`, `app.js`, `kernelsu.js`, `common/cfg.sh`,
  `json/`). Тексты — RU и EN.
- `LICENSES/`, `NOTICE`, `THIRD_PARTY_NOTICES.md`, `CREDITS.md` — атрибуция бэкендов.

## Проверки перед пушем
- Шелл: `for f in $(git ls-files '*.sh'); do sh -n "$f" || echo "FAIL $f"; done`.
- Установка и удаление бэкендов: `sh tests/install_backends.sh`.
- Список приложений TEESimulator: `sh tests/teesim_targets.sh`.
- WebUI: `node --check webroot/app.js && node --check webroot/kernelsu.js`.
- JSON: `for j in $(git ls-files 'webroot/json/*.json' '*.json'); do node -e "JSON.parse(require('fs').readFileSync('$j','utf8'))" || echo "FAIL $j"; done`.
- При смене версии: `module.prop` (`version`+`versionCode`) и `CHANGELOG.md` идут вместе.

## Принципы кода
- **Ничего не выдумывать.** Проверяй наличие файла/символа/команды перед использованием,
  честно падай в документированный путь, сообщай *unknown* вместо догадки. Keybox и PIF
  должны тянуть только реальные данные (каталог/autopif), без фабрикации fingerprint'ов.
- **Один владелец на поверхность.** KRINTEGRITY — единственный писатель свойств аттестации,
  когда установлен; KriSUSFS отдаёт их через `stack_props_owned()`. Не дублировать проходы
  (PIF не должен повторно ставить boot-state ключи, которые ставит `lib/props.sh`).
- **Ровно один keystore-движок активен.** teesim и trickystore взаимоисключающи.
- При правке функции обновляй её спутников: README (EN/RU), тексты WebUI (RU/EN), CHANGELOG.
- Никогда не добавляй в репозиторий серийники, IMEI, данные аккаунтов, идентификаторы сети
  или логи устройства.

## Авторство: один контрибьютор — krilikd
- Каждый коммит — от `krilikd <240499721+krilikd@users.noreply.github.com>`, и автор, и
  коммиттер: `git -c user.name=krilikd -c user.email=240499721+krilikd@users.noreply.github.com commit …`.
- Никаких строк `Co-Authored-By`, `Claude-Session`, `Signed-off-by` от других; никаких
  упоминаний ассистента и идентификаторов моделей в коммитах, коде, PR и документации.
- PR ботов (dependabot и др.) не сливать кнопкой — переносить изменение своим коммитом krilikd.
- Force-push — только по отдельной просьбе владельца.
