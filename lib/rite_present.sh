#!/system/bin/sh
# shellcheck shell=sh disable=SC2034
# ─────────────────────────────────────────────────────────────────────────────
# KRINTEGRITY — masonic presentation filter for the rite (Action) output.
#
# The root manager's "Action" screen shows action.sh's raw stdout verbatim: we
# cannot style it with HTML/CSS, only the TEXT. This filter reads the raw rite
# log on stdin and writes a localized, emoji, KRILIKD FACTORY masonic "scroll"
# to stdout. action.sh pipes its pipeline through it:
#     { …pipeline… } 2>&1 | sh lib/rite_present.sh | tee -a "$ACTION_LOG"
#
# It is DISPLAY ONLY — all rite WORK happens upstream in action.sh's block, so a
# fault here can never change what the rite does. It must therefore never exit
# before EOF and never error out (no `set -e`), or the upstream writer could take
# SIGPIPE: the default branch passes unknown lines through, indented.
#
# Language follows the device locale (English is the honest fallback, per the
# owner's rule). Keep the catalog in step with the lines action.sh / features
# emit — when a log line changes, update its pattern below.
# ─────────────────────────────────────────────────────────────────────────────

# Debug logs are tagged ([I]/[W]/…) and meant to be read raw — don't beautify.
[ "${SPECTER_LOG_LEVEL:-info}" = "debug" ] && exec cat

# ---- device language (same resolution as the module card, lib/desc.sh) --------
# Call getprop by absolute path too: some contexts lack /system/bin in PATH and a
# bare getprop silently fails (→ English) even on a non-English device.
_rl_gp() { getprop "$1" 2>/dev/null || /system/bin/getprop "$1" 2>/dev/null || true; }
_rl=$(_rl_gp persist.sys.locale)
[ -z "$_rl" ] && _rl=$(_rl_gp ro.product.locale)
[ -z "$_rl" ] && _rl=$(_rl_gp persist.sys.language)
[ -z "$_rl" ] && _rl=en
_rl=$(printf '%s' "$_rl" | cut -d- -f1 | cut -d_ -f1 | tr 'A-Z' 'a-z')

# ---- English defaults (fallback for every unlisted language) ------------------
H="RITE OF INTEGRITY"
SUB="KRILIKD FACTORY · KRINTEGRITY Lodge"
S_ENGINE="Keystore engine · KriKey"; S_TARGET="App targets"; S_PATCH="Security patch"
S_KEYBOX="Keybox seal"; S_PIF="Device fingerprint · KriPIF"; S_GMS="Google services"
S_HMA="App-list hiding"; S_PLAY="Google Play"
ENGINE_UP="engine raised"; TARGET_AUTO="automatic targets"
KEYBOX_OK="healthy seal kept"; KEYBOX_NEW="new seal installed"; PIF_OK="fingerprint sealed"
FALLBACK="chosen device unavailable — a valid Pixel was taken instead"
GMS_OK="services restarted"; PLAY_OK="Play re-attested — reopen it and sign in"
STRONG_OK="STRONG ready — valid seal, engine lit"
STRONG_NO="STRONG not locally confirmed — Google has the final word"
EXPIRE="seal expires soon"; DEVICE="device"; PATCHLBL="patch"; STEP_OK="done"
DONE="The Seal is laid — the rite is complete"
MOTTO="The Seal of the Great Architect is true"; CLOSE="You may close this window"

case "$_rl" in
  ru) H="ОБРЯД ЦЕЛОСТНОСТИ"; SUB="KRILIKD FACTORY · Ложа KRINTEGRITY"; S_ENGINE="Движок keystore · KriKey"; S_TARGET="Цели приложений"; S_PATCH="Патч безопасности"; S_KEYBOX="Печать keybox"; S_PIF="Отпечаток устройства · KriPIF"; S_GMS="Сервисы Google"; S_HMA="Скрытие списка приложений"; S_PLAY="Google Play"; ENGINE_UP="движок поднят"; TARGET_AUTO="автоматические цели"; KEYBOX_OK="здоровая печать сохранена"; KEYBOX_NEW="установлена новая печать"; PIF_OK="отпечаток скреплён"; FALLBACK="выбранное устройство недоступно — взят валидный Pixel"; GMS_OK="сервисы перезапущены"; PLAY_OK="Play переаттестован — открой заново и войди"; STRONG_OK="STRONG готов — печать верна, движок зажжён"; STRONG_NO="STRONG локально не подтверждён — решает Google"; EXPIRE="печать скоро истекает"; DEVICE="устройство"; PATCHLBL="патч"; STEP_OK="готово"; DONE="Печать наложена — обряд завершён"; MOTTO="Печать Великого Архитектора верна"; CLOSE="Можно закрыть это окно" ;;
  uk) H="ОБРЯД ЦІЛІСНОСТІ"; SUB="KRILIKD FACTORY · Ложа KRINTEGRITY"; S_ENGINE="Рушій keystore · KriKey"; S_TARGET="Цілі застосунків"; S_PATCH="Патч безпеки"; S_KEYBOX="Печатка keybox"; S_PIF="Відбиток пристрою · KriPIF"; S_GMS="Сервіси Google"; S_HMA="Приховання списку застосунків"; S_PLAY="Google Play"; ENGINE_UP="рушій піднято"; TARGET_AUTO="автоматичні цілі"; KEYBOX_OK="справну печатку збережено"; KEYBOX_NEW="встановлено нову печатку"; PIF_OK="відбиток скріплено"; FALLBACK="обраний пристрій недоступний — взято валідний Pixel"; GMS_OK="сервіси перезапущено"; PLAY_OK="Play переатестовано — відкрий знову та увійди"; STRONG_OK="STRONG готовий — печатка вірна, рушій засвічено"; STRONG_NO="STRONG локально не підтверджено — вирішує Google"; EXPIRE="печатка скоро спливає"; DEVICE="пристрій"; PATCHLBL="патч"; STEP_OK="готово"; DONE="Печатку накладено — обряд завершено"; MOTTO="Печатка Великого Архітектора вірна"; CLOSE="Можна закрити це вікно" ;;
  de) H="RITUS DER INTEGRITÄT"; SUB="KRILIKD FACTORY · Loge KRINTEGRITY"; S_ENGINE="Keystore-Engine · KriKey"; S_TARGET="App-Ziele"; S_PATCH="Sicherheitspatch"; S_KEYBOX="Keybox-Siegel"; S_PIF="Geräte-Fingerabdruck · KriPIF"; S_GMS="Google-Dienste"; S_HMA="App-Listen-Verbergung"; S_PLAY="Google Play"; ENGINE_UP="Engine erhoben"; TARGET_AUTO="automatische Ziele"; KEYBOX_OK="gesundes Siegel behalten"; KEYBOX_NEW="neues Siegel installiert"; PIF_OK="Fingerabdruck besiegelt"; FALLBACK="gewähltes Gerät nicht verfügbar — gültiges Pixel genommen"; GMS_OK="Dienste neu gestartet"; PLAY_OK="Play neu attestiert — erneut öffnen und anmelden"; STRONG_OK="STRONG bereit — Siegel gültig, Engine entzündet"; STRONG_NO="STRONG lokal nicht bestätigt — Google entscheidet"; EXPIRE="Siegel läuft bald ab"; DEVICE="Gerät"; PATCHLBL="Patch"; STEP_OK="fertig"; DONE="Das Siegel ist gelegt — der Ritus ist vollendet"; MOTTO="Das Siegel des Großen Baumeisters ist echt"; CLOSE="Du kannst dieses Fenster schließen" ;;
  es) H="RITO DE INTEGRIDAD"; SUB="KRILIKD FACTORY · Logia KRINTEGRITY"; S_ENGINE="Motor keystore · KriKey"; S_TARGET="Objetivos de apps"; S_PATCH="Parche de seguridad"; S_KEYBOX="Sello keybox"; S_PIF="Huella del dispositivo · KriPIF"; S_GMS="Servicios de Google"; S_HMA="Ocultación de la lista de apps"; S_PLAY="Google Play"; ENGINE_UP="motor alzado"; TARGET_AUTO="objetivos automáticos"; KEYBOX_OK="sello sano conservado"; KEYBOX_NEW="nuevo sello instalado"; PIF_OK="huella sellada"; FALLBACK="dispositivo elegido no disponible — se tomó un Pixel válido"; GMS_OK="servicios reiniciados"; PLAY_OK="Play reatestiguado — ábrelo de nuevo e inicia sesión"; STRONG_OK="STRONG listo — sello válido, motor encendido"; STRONG_NO="STRONG no confirmado localmente — decide Google"; EXPIRE="el sello caduca pronto"; DEVICE="dispositivo"; PATCHLBL="parche"; STEP_OK="listo"; DONE="El Sello está puesto — el rito ha concluido"; MOTTO="El Sello del Gran Arquitecto es verdadero"; CLOSE="Puedes cerrar esta ventana" ;;
  fr) H="RITE D'INTÉGRITÉ"; SUB="KRILIKD FACTORY · Loge KRINTEGRITY"; S_ENGINE="Moteur keystore · KriKey"; S_TARGET="Cibles d'applis"; S_PATCH="Correctif de sécurité"; S_KEYBOX="Sceau keybox"; S_PIF="Empreinte de l'appareil · KriPIF"; S_GMS="Services Google"; S_HMA="Masquage de la liste d'applis"; S_PLAY="Google Play"; ENGINE_UP="moteur élevé"; TARGET_AUTO="cibles automatiques"; KEYBOX_OK="sceau sain conservé"; KEYBOX_NEW="nouveau sceau installé"; PIF_OK="empreinte scellée"; FALLBACK="appareil choisi indisponible — un Pixel valide a été pris"; GMS_OK="services redémarrés"; PLAY_OK="Play réattesté — rouvre-le et connecte-toi"; STRONG_OK="STRONG prêt — sceau valide, moteur allumé"; STRONG_NO="STRONG non confirmé localement — Google décide"; EXPIRE="le sceau expire bientôt"; DEVICE="appareil"; PATCHLBL="correctif"; STEP_OK="terminé"; DONE="Le Sceau est posé — le rite est accompli"; MOTTO="Le Sceau du Grand Architecte est vrai"; CLOSE="Tu peux fermer cette fenêtre" ;;
  pt) H="RITO DE INTEGRIDADE"; SUB="KRILIKD FACTORY · Loja KRINTEGRITY"; S_ENGINE="Motor keystore · KriKey"; S_TARGET="Alvos de apps"; S_PATCH="Patch de segurança"; S_KEYBOX="Selo keybox"; S_PIF="Impressão do dispositivo · KriPIF"; S_GMS="Serviços Google"; S_HMA="Ocultação da lista de apps"; S_PLAY="Google Play"; ENGINE_UP="motor erguido"; TARGET_AUTO="alvos automáticos"; KEYBOX_OK="selo saudável mantido"; KEYBOX_NEW="novo selo instalado"; PIF_OK="impressão selada"; FALLBACK="dispositivo escolhido indisponível — um Pixel válido foi usado"; GMS_OK="serviços reiniciados"; PLAY_OK="Play reatestado — reabra e entre na conta"; STRONG_OK="STRONG pronto — selo válido, motor aceso"; STRONG_NO="STRONG não confirmado localmente — o Google decide"; EXPIRE="o selo expira em breve"; DEVICE="dispositivo"; PATCHLBL="patch"; STEP_OK="concluído"; DONE="O Selo está posto — o rito está completo"; MOTTO="O Selo do Grande Arquiteto é verdadeiro"; CLOSE="Você pode fechar esta janela" ;;
  it) H="RITO DI INTEGRITÀ"; SUB="KRILIKD FACTORY · Loggia KRINTEGRITY"; S_ENGINE="Motore keystore · KriKey"; S_TARGET="Obiettivi app"; S_PATCH="Patch di sicurezza"; S_KEYBOX="Sigillo keybox"; S_PIF="Impronta del dispositivo · KriPIF"; S_GMS="Servizi Google"; S_HMA="Occultamento elenco app"; S_PLAY="Google Play"; ENGINE_UP="motore elevato"; TARGET_AUTO="obiettivi automatici"; KEYBOX_OK="sigillo sano mantenuto"; KEYBOX_NEW="nuovo sigillo installato"; PIF_OK="impronta sigillata"; FALLBACK="dispositivo scelto non disponibile — preso un Pixel valido"; GMS_OK="servizi riavviati"; PLAY_OK="Play riattestato — riaprilo e accedi"; STRONG_OK="STRONG pronto — sigillo valido, motore acceso"; STRONG_NO="STRONG non confermato localmente — decide Google"; EXPIRE="il sigillo scade presto"; DEVICE="dispositivo"; PATCHLBL="patch"; STEP_OK="fatto"; DONE="Il Sigillo è posto — il rito è compiuto"; MOTTO="Il Sigillo del Grande Architetto è autentico"; CLOSE="Puoi chiudere questa finestra" ;;
  tr) H="BÜTÜNLÜK AYİNİ"; SUB="KRILIKD FACTORY · KRINTEGRITY Locası"; S_ENGINE="Keystore motoru · KriKey"; S_TARGET="Uygulama hedefleri"; S_PATCH="Güvenlik yaması"; S_KEYBOX="Keybox mührü"; S_PIF="Cihaz parmak izi · KriPIF"; S_GMS="Google hizmetleri"; S_HMA="Uygulama listesi gizleme"; S_PLAY="Google Play"; ENGINE_UP="motor yükseltildi"; TARGET_AUTO="otomatik hedefler"; KEYBOX_OK="sağlam mühür korundu"; KEYBOX_NEW="yeni mühür kuruldu"; PIF_OK="parmak izi mühürlendi"; FALLBACK="seçilen cihaz yok — geçerli bir Pixel alındı"; GMS_OK="hizmetler yeniden başlatıldı"; PLAY_OK="Play yeniden doğrulandı — tekrar aç ve giriş yap"; STRONG_OK="STRONG hazır — mühür geçerli, motor yanıyor"; STRONG_NO="STRONG yerel olarak doğrulanmadı — kararı Google verir"; EXPIRE="mührün süresi yakında doluyor"; DEVICE="cihaz"; PATCHLBL="yama"; STEP_OK="tamam"; DONE="Mühür basıldı — ayin tamamlandı"; MOTTO="Ulu Mimar'ın Mührü gerçek"; CLOSE="Bu pencereyi kapatabilirsin" ;;
  zh) H="完整性仪式"; SUB="KRILIKD FACTORY · KRINTEGRITY 分会"; S_ENGINE="Keystore 引擎 · KriKey"; S_TARGET="应用目标"; S_PATCH="安全补丁"; S_KEYBOX="Keybox 印记"; S_PIF="设备指纹 · KriPIF"; S_GMS="Google 服务"; S_HMA="应用列表隐藏"; S_PLAY="Google Play"; ENGINE_UP="引擎已升起"; TARGET_AUTO="自动目标"; KEYBOX_OK="保留健康印记"; KEYBOX_NEW="已安装新印记"; PIF_OK="指纹已封印"; FALLBACK="所选设备不可用 — 已改用有效的 Pixel"; GMS_OK="服务已重启"; PLAY_OK="Play 已重新认证 — 重新打开并登录"; STRONG_OK="STRONG 就绪 — 印记有效，引擎点亮"; STRONG_NO="STRONG 本地未确认 — 由 Google 裁定"; EXPIRE="印记即将到期"; DEVICE="设备"; PATCHLBL="补丁"; STEP_OK="完成"; DONE="印记已落 — 仪式完成"; MOTTO="伟大建筑师的印记为真"; CLOSE="可以关闭此窗口" ;;
esac

RULE="◈ ───────────────────────────── ◈"
IND="     "

# ---- grand header ------------------------------------------------------------
printf '%s\n' "$RULE"
printf '   🔑  %s\n' "$H"
printf '   %s\n' "$SUB"
printf '%s\n' "$RULE"

# ---- stream: map each raw rite line to a masonic, localized line --------------
# Unknown lines pass through indented (never hidden, never fatal).
while IFS= read -r line; do
  case "$line" in
    "") : ;;                                             # swallow blanks; sections add their own
    "Running full integrity pipeline") : ;;              # the header already opened the rite
    "Full integrity pipeline completed")
      printf '\n%s\n' "$RULE"
      printf '   ✨  %s\n' "$DONE"
      printf '   «%s»\n' "$MOTTO"
      printf '   %s\n' "$CLOSE"
      printf '%s\n' "$RULE" ;;
    "Action has ended, please exit") : ;;

    "-> Keystore engine"*)  printf '\n🕯  %s\n' "$S_ENGINE" ;;
    "Starting keystore engine"*) printf '%s✅ %s\n' "$IND" "$ENGINE_UP" ;;

    "-> App Targeting:")     printf '\n🎯  %s\n' "$S_TARGET" ;;
    "Auto-targeting is enabled"*) printf '%s✅ %s\n' "$IND" "$TARGET_AUTO" ;;
    "Target management complete") printf '%s✅ %s\n' "$IND" "$STEP_OK" ;;

    "-> Security Patch:")    printf '\n🛡️  %s\n' "$S_PATCH" ;;
    "Applied security patch"*) printf '%s✅ %s · %s\n' "$IND" "$PATCHLBL" "${line##*: }" ;;
    "Security patch manually set to "*) printf '%s✅ %s · %s\n' "$IND" "$PATCHLBL" "${line##*set to }" ;;

    "-> Keybox:")            printf '\n🔑  %s\n' "$S_KEYBOX" ;;
    "Current keybox is healthy"*|"No newer keybox available"*) printf '%s✅ %s\n' "$IND" "$KEYBOX_OK" ;;
    "Keybox installed successfully"|"Keybox install complete") printf '%s✅ %s\n' "$IND" "$KEYBOX_NEW" ;;

    "-> KriPIF:")            printf '\n🧬  %s\n' "$S_PIF" ;;
    "Selected Device: "*|"Pinned device applied: "*|"Fallback device applied: "*) printf '%s🧬 %s · %s\n' "$IND" "$DEVICE" "${line##*: }" ;;
    "Warning: Pinned device "*) printf '%s⚠️ %s\n' "$IND" "$FALLBACK" ;;
    "KriPIF fingerprint updating complete") printf '%s✅ %s\n' "$IND" "$PIF_OK" ;;

    "-> GMS:")               printf '\n♻️  %s\n' "$S_GMS" ;;
    "Force-stopped "[0-9]*" packages"|"Safe refresh complete") printf '%s✅ %s\n' "$IND" "$GMS_OK" ;;

    "-> HMA-OSS Config:")    printf '\n🫥  %s\n' "$S_HMA" ;;
    "HMA-OSS configuration complete") printf '%s✅ %s\n' "$IND" "$STEP_OK" ;;

    "STRONG readiness: READY"*)            printf '\n%s🏅 %s\n' "$IND" "$STRONG_OK" ;;
    "Warning: STRONG readiness: NOT READY"*) printf '\n%s⚠️ %s\n' "$IND" "$STRONG_NO" ;;
    "Warning: Keybox expires soon: "*)     printf '%s⚠️ %s · %s\n' "$IND" "$EXPIRE" "${line##*: }" ;;

    "-> Google Play:")       printf '\n🏛️  %s\n' "$S_PLAY" ;;
    "Re-attest complete"*)   printf '%s✅ %s\n' "$IND" "$PLAY_OK" ;;

    # swallow the noisy / purely-technical detail lines
    "Starting KriPIF fingerprint update"|"Detected: "*|"Starting GMS management"|"Force-stopped "*|"Safe refresh: "*|"Re-attest: force-stop"*|"Play Store: "*|"First boot — reporting"*|"Re-attest disabled"*|"Already done once"*|"Warning: One-time Play re-cert deferred"*|"Downloading keybox"*|"Fetching available keyboxes"*|"Installing selected keybox"*) : ;;

    # any other section header → generic bullet; any other warning → flagged
    "-> "*)       _h=${line#-> }; printf '\n🔹  %s\n' "${_h%:}" ;;
    "Warning: "*) printf '%s⚠️ %s\n' "$IND" "${line#Warning: }" ;;
    "Error: "*)   printf '%s❌ %s\n' "$IND" "${line#Error: }" ;;
    *)            printf '%s%s\n' "$IND" "$line" ;;      # unknown detail: keep, indented
  esac
done

exit 0
