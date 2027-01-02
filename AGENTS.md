# KRINTEGRITY — инструкции для ассистента

KRINTEGRITY — слой **аттестации** стека KRILIKD: Play Integrity, keystore/TEE-аттестация и
скрытие рута одним флешируемым модулем. Это control plane (на основе Specter), который
**вендорит и ведёт** свои движки внутри ЕДИНСТВЕННОГО модуля (true All-in-One): в менеджере
виден только `krintegrity`, без отдельных модулей движков (KriKey/KriPIF). Отвечай владельцу по-русски.

Релизная ветка — `main`; перед работой сверься с `git log origin/main`. Рабочая ветка для
правок — та, что указана в задании; PR не создавать, пока владелец не попросит.

## Карта репозитория
- `customize.sh` — установщик монолита: вендорит движок OMK внутрь модуля, удаляет старые
  модули-сиблинги (`tricky_store`/`teesim`/`TA_utl`/`oh_my_keymint` и standalone PIF),
  раскладывает PIF-стеш в `modules/playintegrityfork` БЕЗ `module.prop` (чтобы менеджер его
  не показывал), гасит конфликты (`config/conflicts.txt`), сохраняет PIF-конфиг.
- `lib/` — контракты: `keystore.sh` (два встроенных движка: основной `omk` и явно выбираемый
  `trickystore`/TEESimulator-RS; активен строго один, выбор применяется при загрузке),
  `keystore_toml.sh` ([trust]/scoop), `keybox.sh` (каталог/валидность/RKP),
  `props.sh` (boot-state), `pif_preferred.sh`, `constants.sh`, `common.sh`.
- `features/` — действия WebUI и пайплайна (keybox, pif, security_patch, gms,
  gms_reset, live_status, google_check, omk_early, play_report…).
- `krintegrity_backends/` — вендоренные движки, запускаются ИЗ самого модуля
  (не отдельные модули): `omk/` (KriKey — keystore2-демоны `daemon`+`daemon-injector`,
  данные в `/data/misc/keystore/omk`; SELinux-правила слиты в корневой `sepolicy.rule`),
  `pif/` (исходные профили и autopif tooling без второго модуля). Корневой
  `zygisk/arm64-v8a.so` — единый OMK payload для PIF, Soter, EngineerMode и
  PackageManager StrongBox mask. Маска загружает in-memory DEX и напрямую меняет
  singleton-Map `SystemConfig` без LSPlant/Dobby и ART hooks; EngineerMode bridge
  лежит отдельно в `libs/arm64-v8a/libomk_engineer.so`.
- `webroot/` — масонский WebUI (`index.html`, `app.js`, `kernelsu.js`, `common/cfg.sh`,
  `json/`). Тексты — RU и EN.
- `LICENSES/`, `NOTICE`, `THIRD_PARTY_NOTICES.md`, `CREDITS.md` — атрибуция бэкендов.

## Проверки перед пушем
- Контракт стека: `sh tests/stack_reader.sh`; `lib/krilikd_stack.sh` и `webroot/krilikd_stack.js` —
  копии эталона из KRILIKD-KERNEL `docs/stack`: правь сначала эталон, потом копии (CI `krilikd-stack.yml`).
- Шелл: `for f in $(git ls-files '*.sh'); do sh -n "$f" || echo "FAIL $f"; done`.
- On-device скрипты (`service.sh`, `post-fs-data.sh`, `features/*.sh`, `lib/*.sh`) —
  дополнительно `mksh -n`, т.к. менеджеры рута исполняют их через mksh.
- OMK-движок на месте: `test -x krintegrity_backends/omk/daemon && test -x
  krintegrity_backends/omk/daemon-injector && test -f
  krintegrity_backends/omk/libs/arm64-v8a/keymint && test -f
  zygisk/arm64-v8a.so && test -f libs/arm64-v8a/libomk_engineer.so`.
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
- **Ровно один keystore-движок активен.** KriKey/CMK остаётся default; TEESimulator-RS —
  явная альтернатива после полной перезагрузки. Requested и active состояния не смешивать;
  живой прежний backend при soft reboot не убивать и не запускать второй поверх него.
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
