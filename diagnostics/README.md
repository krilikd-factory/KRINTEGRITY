# KRINTEGRITY diagnostics

## integrity_tuner.sh — авто-подбор настроек под Play Integrity

Скрипт перебирает настройки KRINTEGRITY (отпечаток Pixel, дата патча безопасности,
keybox) и после каждого изменения сам открывает приложение **Play Integrity API Checker**
(`gr.nikolasspyr.integritycheck`), жмёт **Check** и читает реальный вердикт
**BASIC / DEVICE / STRONG** по иконкам результата. Все комбинации пишутся в CSV, так что
видно, какие настройки действительно проходят.

> Важно: собственный «verdict: STRONG» модуля — это лишь локальная проверка
> (keybox валиден, не отозван, не просрочен). Истина — вердикт приложения-чекера после
> свежей аттестации Google. Скрипт верит приложению.

### Что нужно
- **root** (KernelSU/APatch/Magisk);
- установленный KRINTEGRITY и приложение **Play Integrity API Checker**;
- экран **разблокирован** и **интернет** всё время работы (нажатия идут через `input`);
- только штатные инструменты Android (`uiautomator`, `input`, `am`, `pm`, `grep`, `sed`) —
  ни ПК, ни python не нужны.

### Запуск (на самом телефоне)
```sh
# Termux / adb shell / терминал KernelSU — как root:
su -c 'sh /sdcard/integrity_tuner.sh'
```
Скопируй скрипт на телефон (например в `/sdcard/`) и запусти. Он сам перезайдёт под root.

### Частые варианты
```sh
# свои кейбоксы: положи *.xml в папку и укажи её
su -c 'sh /sdcard/integrity_tuner.sh --keybox-dir /sdcard/keyboxes --minutes 90'

# только конкретные отпечатки, остановиться на первом STRONG
su -c 'sh /sdcard/integrity_tuner.sh --devices "panther_beta husky_beta tokay_beta" --stop-on-strong'

# посмотреть план без запуска / список устройств
su -c 'sh /sdcard/integrity_tuner.sh --dry-run'
su -c 'sh /sdcard/integrity_tuner.sh --list'

# все опции
su -c 'sh /sdcard/integrity_tuner.sh --help'
```

### Результаты
- `/sdcard/krintegrity_tuner/results-<дата>.csv` — таблица: отпечаток, патч, keybox,
  basic/device/strong, локальный `strong_ready`, ошибка;
- `/sdcard/krintegrity_tuner/tuner-<дата>.log` — полный лог;
- в конце печатается список комбинаций со `STRONG = Pass` и `DEVICE = Pass`.

### Оговорки
- **Pixel 6a (`bluejay_beta`) исключён всегда** (заблокирован).
- Pixel 10/11 (first API ≥ 36) по умолчанию не берутся — с не-RKP keybox они обычно валят
  STRONG; добавить их можно через `--live-devices` или `--devices`.
- Движок (TrickyStore ↔ TEESimulator) **не переключается** — это требует ребута. Задай движок
  заранее сам, затем запускай тюнер.
- Пауза между проверками ≥ 15 с, чтобы не словить `TOO_MANY_REQUESTS` от Integrity API.
- TAKR-кейбоксы (keybox.kowx712.cc) скачать headless нельзя (Cloudflare Turnstile) —
  скачай их в приложении заранее и сложи в `--keybox-dir`, либо тюнер проверит уже
  установленный (`keep`).
