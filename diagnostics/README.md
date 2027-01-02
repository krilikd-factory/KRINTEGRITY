# KRINTEGRITY diagnostics

## integrity_tuner.sh — авто-решатель настроек аттестации

Скрипт перебирает настройки KRINTEGRITY и после каждого изменения сам открывает приложения-чекеры,
запускает проверку и читает **реальный** вердикт, записывая каждую комбинацию в CSV. Два чекера:

- **Play Integrity API Checker** (`gr.nikolasspyr.integritycheck`) — жмёт **Check**, читает
  **BASIC / DEVICE / STRONG** по `content-desc` иконок (а если не прочиталось — по цвету пикселя).
  Кнопка «Сверить с Google» (`--verdict`) понимает ещё **SPIC** (`com.henrikherzig.playintegritychecker`):
  он спрашивается, если первого чекера нет или тот не дал ответа. Перебор настроек идёт только через первый.
- **Key Attestation** (`io.github.vvb2060.keyattestation`, vvb2060) — читает **состояние
  загрузчика** (locked/unlocked), **тип корневого сертификата** (google-hw / rkp / knox / oem /
  aosp-sw / untrusted), **уровень** (StrongBox / TEE / Software) и, по запросу, **ID-аттестацию
  ключа** (serial/IMEI). Чекер опционален — если не установлен, колонки KA будут `na`.

> Важно: собственный «verdict: STRONG» модуля — лишь локальная проверка (keybox валиден, не
> отозван, не просрочен). Истина — вердикт приложений после свежей аттестации Google/Keystore.
> Скрипт верит приложениям, а не локальной прикидке.

### Размерности перебора
| | что меняется | ребут? |
|---|---|---|
| движок | teesim ↔ trickystore | **да** (только в `--solve`) |
| keybox | текущий + каждый `.xml` из `--keybox-dir` | нет (ставится вживую + перезапуск GMS) |
| pif | отпечаток Pixel из пула / живого списка | нет |
| патч | дата патча безопасности / device_default | нет |

### Два режима
- **обычный** (без флага): перебор keybox × pif × патч на **текущем** движке. Без ребутов.
- **`--solve`**: ещё и перебор движков. **Переживает перезагрузки**: применяет комбинацию, при
  смене движка перезагружается, ты вводишь пароль расшифровки — и скрипт **сам продолжает** после
  загрузки (boot-хук перезапускает его). Идёт, **пока в Play Integrity не будет 3 зелёных**
  (BASIC+DEVICE+STRONG = Pass), либо пока не переберёт все комбинации. **Сторож загрузки**
  автоматически вернёт исходный движок, если смена движка не загрузилась 3 раза подряд — ты не
  останешься в bootloop.

### Что нужно
- **root** (KernelSU/APatch/Magisk), установленный KRINTEGRITY;
- приложение **Play Integrity API Checker** (обязательно) и **Key Attestation** (желательно);
- экран **разблокирован** и **интернет** во время проверок;
- только штатные инструменты Android (`uiautomator`, `input`, `am`, `pm`, `screencap`, `grep`,
  `sed`, `od`, `dd`) — ни ПК, ни python.

### Запуск (на самом телефоне, как root)
```sh
# обычный прогон на текущем движке (без ребутов):
su -c 'sh /sdcard/integrity_tuner.sh'

# полный решатель с перебором движков и ребутами (вводи пароль при перезагрузках):
su -c 'sh /sdcard/integrity_tuner.sh --solve --keybox-dir /sdcard/keyboxes'

# решатель + строгая ID-аттестация ключа как доп. условие остановки:
su -c 'sh /sdcard/integrity_tuner.sh --solve --engines "trickystore teesim" --want-id-attest'

# прервать решатель: снять boot-хуки, вернуть исходный движок, очистить статус
su -c 'sh /sdcard/integrity_tuner.sh --abort'

# план/список без запуска, и все опции
su -c 'sh /sdcard/integrity_tuner.sh --list'
su -c 'sh /sdcard/integrity_tuner.sh --help'
```
Для `--solve` запускай с **абсолютным** путём: скрипт копирует себя в `/data/adb/krintegrity_sweep/`,
чтобы возобновляться после загрузки.

### Результаты
- `/sdcard/krintegrity_tuner/results-<дата>.csv` — колонки:
  `ts,idx,engine,device,model,patch,keybox,basic,device_v,strong,ka_boot,ka_root,ka_level,ka_id,ka_err,local_strong_ready,note`;
- `/sdcard/krintegrity_tuner/tuner-<дата>.log` — полный лог;
- состояние/логи решателя: `/data/adb/krintegrity_sweep/` (`state`, `resume.log`, `events.log`);
- в конце печатаются: комбинации с **3 зелёными PI**, с **bootloader=locked + доверенный root**,
  и (если удалось) с **прошедшей ID-аттестацией**.

### Полная очистка решателя (если `--abort` недоступен)
```sh
rm -rf /data/adb/krintegrity_sweep
rm -f /data/adb/service.d/krintegrity_sweep_resume.sh \
      /data/adb/post-fs-data.d/krintegrity_sweep_guard.sh
```

### Оговорки (честно)
- **STRONG** требует валидного **аппаратного** keybox. Если ни один keybox на этом устройстве не
  даёт STRONG — ни одна комбинация не даст; решатель сообщит лучшее достигнутое.
- **Загрузчик=locked и тип корневого сертификата** в Key Attestation **зависят от keybox/движка**
  и достижимы (это штатное поведение подписи листа KriKey) — скрипт их читает и показывает.
- **ID-аттестация устройства** (serial/IMEI, ошибка `CANNOT_ATTEST_IDS` / внутренний Keystore −66)
  — самый трудный под-случай: вшитый/утёкший keybox только пере-подписывает **лист** и не может
  подделать сравнение ID внутри TEE с заводскими идентификаторами. На спуфе она, как правило, не
  проходит независимо от keybox (и в приложении vvb2060 вообще запрашивается только через
  Shizuku/Sui). Это не влияет на bootloader/root и на Play Integrity. См. задачу RKP-привязки.
- **Pixel 6a (`bluejay_beta`) исключён всегда**; Pixel 10/11 (first API ≥ 36) по умолчанию не
  берутся (с не-RKP keybox валят STRONG) — добавляй через `--live-devices`/`--devices`.
- Пауза между проверками ≥ 15 с (иначе `TOO_MANY_REQUESTS`). Чекер 1nikolas бьёт в свой общий
  Google-проект, так что при его перегрузке возможны ошибки сервера не по твоей вине.
- TAKR-кейбоксы (keybox.kowx712.cc) headless не скачать (Cloudflare Turnstile) — скачай их в
  приложении заранее и сложи в `--keybox-dir`, либо проверяй уже установленный (`keep`).
- `--want-id-attest` тапает пункты меню Key Attestation (Use Shizuku → Attest device serial) —
  это **best-effort**; нужен живой Shizuku/Sui (на KernelSU Sui обычно уже есть).
