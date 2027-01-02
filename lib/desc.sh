# shellcheck shell=sh
# Module description, compute and apply rich status line.
# Provides refresh_module_description() for boot-time and on-demand use.

refresh_module_description() {
  ksm_enforce_singleton >/dev/null

  detect_keystore_manager

  # Resolve the module root robustly. cfg.sh calls us with only MODULE_ROOT set,
  # while service.sh/action.sh set MODDIR; using a bare $MODDIR here made a WebUI
  # toggle read keybox_info.json from "/webroot/..." (wrong path) and paint a
  # false "No keybox" on the card. Prefer whichever is set.
  _desc_root="${MODDIR:-${MODULE_ROOT:-/data/adb/modules/krintegrity}}"

  # Keep the card LIVE and honest: regenerate the keybox verdict when it is stale,
  # so the status reflects the real state at boot and after any change — not only
  # after the Action/"Освятить" button (previously the sole refresher of this
  # JSON). --if-needed is a cheap no-op when the installed keybox is already fresh.
  #
  # BUT the interactive WebUI toggle path (cfg.sh) sets DESC_SKIP_KEYBOX_REFRESH=1:
  # a config toggle never changes the installed keybox, and for an unhealthy/AOSP
  # keybox --if-needed falls through to openssl + (possibly) network, which would
  # block the switch. So skip the regeneration there and just repaint from the
  # cached keybox_info.json below. Boot/action/scheduler/inotify do NOT set the
  # flag, so they keep the keybox verdict live.
  if [ "${DESC_SKIP_KEYBOX_REFRESH:-0}" != "1" ] && [ -f "$_desc_root/features/keybox_info.sh" ]; then
    sh "$_desc_root/features/keybox_info.sh" --if-needed >/dev/null 2>&1 || true
  fi

  # ---- Multilingual masonic status (adapts to the device language) --------------
  # The module card has no per-language mechanism of its own, so KRINTEGRITY picks
  # the device locale itself and writes the card in that tongue. English defaults
  # below are the honest fallback for any language not listed (owner's rule), then
  # a per-language case overrides them. Emojis and the lodge name stay universal.
  # Call getprop by absolute path too: some contexts lack /system/bin in PATH and a
  # bare getprop silently fails (→ English) even on a non-English device.
  _kri_gp() { getprop "$1" 2>/dev/null || /system/bin/getprop "$1" 2>/dev/null || true; }
  _kri_lang=$(_kri_gp persist.sys.locale)
  [ -z "$_kri_lang" ] && _kri_lang=$(_kri_gp ro.product.locale)
  [ -z "$_kri_lang" ] && _kri_lang=$(_kri_gp persist.sys.language)
  [ -z "$_kri_lang" ] && _kri_lang="en"
  _kri_lang=$(echo "$_kri_lang" | cut -d- -f1 | cut -d_ -f1 | tr 'A-Z' 'a-z')

  L_AWAIT="awaiting consecration — tap \"Consecrate device\""
  L_ENGINE="attestation engine inactive"
  L_CONFLICT="Conflict"
  L_REVOKED="❌ seal revoked"
  L_AOSP="❌ AOSP seal"
  L_NOTYET="❌ seal not yet valid"
  L_EXPIRED="❌ seal expired"
  L_SOFT="⚠️ seal questioned"
  L_UNREC="⚠️ seal unrecognized"
  L_VALID="✅ Seal of the Great Architect is true"
  L_MISSING="❌ seal absent — consecrate the device"
  case "$_kri_lang" in
    ru) L_AWAIT="ожидает освящения — нажми «Освятить устройство»"; L_ENGINE="движок аттестации не активен"; L_CONFLICT="Конфликт"; L_REVOKED="❌ печать отозвана"; L_AOSP="❌ печать AOSP"; L_NOTYET="❌ печать ещё не действует"; L_EXPIRED="❌ печать истекла"; L_SOFT="⚠️ печать под вопросом"; L_UNREC="⚠️ печать не распознана"; L_VALID="✅ Печать Великого Архитектора верна"; L_MISSING="❌ печать отсутствует — освяти устройство" ;;
    uk) L_AWAIT="очікує освячення — натисни «Освятити пристрій»"; L_ENGINE="рушій атестації не активний"; L_CONFLICT="Конфлікт"; L_REVOKED="❌ печатку відкликано"; L_AOSP="❌ печатка AOSP"; L_NOTYET="❌ печатка ще не діє"; L_EXPIRED="❌ печатка протермінована"; L_SOFT="⚠️ печатка під питанням"; L_UNREC="⚠️ печатку не розпізнано"; L_VALID="✅ Печатка Великого Архітектора вірна"; L_MISSING="❌ печатка відсутня — освяти пристрій" ;;
    de) L_AWAIT="erwartet Weihe — auf „Gerät weihen“ tippen"; L_ENGINE="Attestierungs-Engine inaktiv"; L_CONFLICT="Konflikt"; L_REVOKED="❌ Siegel widerrufen"; L_AOSP="❌ AOSP-Siegel"; L_NOTYET="❌ Siegel noch nicht gültig"; L_EXPIRED="❌ Siegel abgelaufen"; L_SOFT="⚠️ Siegel fraglich"; L_UNREC="⚠️ Siegel nicht erkannt"; L_VALID="✅ Siegel des Großen Baumeisters ist echt"; L_MISSING="❌ Siegel fehlt — weihe das Gerät" ;;
    es) L_AWAIT="esperando consagración — toca «Consagrar dispositivo»"; L_ENGINE="motor de atestación inactivo"; L_CONFLICT="Conflicto"; L_REVOKED="❌ sello revocado"; L_AOSP="❌ sello AOSP"; L_NOTYET="❌ sello aún no válido"; L_EXPIRED="❌ sello caducado"; L_SOFT="⚠️ sello en duda"; L_UNREC="⚠️ sello no reconocido"; L_VALID="✅ El Sello del Gran Arquitecto es verdadero"; L_MISSING="❌ sello ausente — consagra el dispositivo" ;;
    fr) L_AWAIT="en attente de consécration — appuie sur « Consacrer l'appareil »"; L_ENGINE="moteur d'attestation inactif"; L_CONFLICT="Conflit"; L_REVOKED="❌ sceau révoqué"; L_AOSP="❌ sceau AOSP"; L_NOTYET="❌ sceau pas encore valide"; L_EXPIRED="❌ sceau expiré"; L_SOFT="⚠️ sceau douteux"; L_UNREC="⚠️ sceau non reconnu"; L_VALID="✅ Le Sceau du Grand Architecte est vrai"; L_MISSING="❌ sceau absent — consacre l'appareil" ;;
    pt) L_AWAIT="aguardando consagração — toque em «Consagrar dispositivo»"; L_ENGINE="motor de atestação inativo"; L_CONFLICT="Conflito"; L_REVOKED="❌ selo revogado"; L_AOSP="❌ selo AOSP"; L_NOTYET="❌ selo ainda não válido"; L_EXPIRED="❌ selo expirado"; L_SOFT="⚠️ selo em dúvida"; L_UNREC="⚠️ selo não reconhecido"; L_VALID="✅ O Selo do Grande Arquiteto é verdadeiro"; L_MISSING="❌ selo ausente — consagre o dispositivo" ;;
    it) L_AWAIT="in attesa di consacrazione — tocca «Consacra dispositivo»"; L_ENGINE="motore di attestazione inattivo"; L_CONFLICT="Conflitto"; L_REVOKED="❌ sigillo revocato"; L_AOSP="❌ sigillo AOSP"; L_NOTYET="❌ sigillo non ancora valido"; L_EXPIRED="❌ sigillo scaduto"; L_SOFT="⚠️ sigillo dubbio"; L_UNREC="⚠️ sigillo non riconosciuto"; L_VALID="✅ Il Sigillo del Grande Architetto è autentico"; L_MISSING="❌ sigillo assente — consacra il dispositivo" ;;
    tr) L_AWAIT="kutsama bekliyor — «Cihazı kutsa»ya dokun"; L_ENGINE="doğrulama motoru etkin değil"; L_CONFLICT="Çakışma"; L_REVOKED="❌ mühür iptal edildi"; L_AOSP="❌ AOSP mührü"; L_NOTYET="❌ mühür henüz geçerli değil"; L_EXPIRED="❌ mührün süresi doldu"; L_SOFT="⚠️ mühür şüpheli"; L_UNREC="⚠️ mühür tanınmadı"; L_VALID="✅ Ulu Mimar'ın Mührü gerçek"; L_MISSING="❌ mühür yok — cihazı kutsa" ;;
    zh) L_AWAIT="等待祝圣 —— 点按「祝圣设备」"; L_ENGINE="认证引擎未激活"; L_CONFLICT="冲突"; L_REVOKED="❌ 印记已吊销"; L_AOSP="❌ AOSP 印记"; L_NOTYET="❌ 印记尚未生效"; L_EXPIRED="❌ 印记已过期"; L_SOFT="⚠️ 印记存疑"; L_UNREC="⚠️ 印记无法识别"; L_VALID="✅ 伟大建筑师的印记为真"; L_MISSING="❌ 印记缺失 —— 请祝圣设备" ;;
  esac

  _problems=""

  # Consecration-gated engine (owner's choice): before the first rite the card
  # invites consecration rather than flagging the engine as broken.
  if [ -n "${SPECTER_DIR:-}" ] && [ ! -f "$SPECTER_DIR/.consecrated" ]; then
    _problems="🔑 KRINTEGRITY · $L_AWAIT"
  elif [ "$KSM" = "none" ] || grep -qE '"reason":"engine_(down|unstable)"' "$_desc_root/webroot/json/integrity.json" 2>/dev/null; then
    _problems="🚨 KRINTEGRITY · $L_ENGINE"
  fi

  _cf=""
  while IFS='|' read -r _id _name _type _features _scripts; do
    case "$_id" in ''|\#*) continue ;; esac
    [ "$_type" = "aggressive" ] || continue
    _conflict_detect "$_id" || continue
    _cf="${_cf}${_cf:+, }$_id"
  done < "$CONFIG_DIR/conflicts.txt"
  [ -n "$_cf" ] && _problems="${_problems}${_problems:+ · }🚨 $L_CONFLICT: $_cf"

  if [ -n "$_problems" ]; then
    _new_desc="$_problems"
  else
    _kb_json="$_desc_root/webroot/json/keybox_info.json"
    _kb_info=$(head -c 512 "$_kb_json" 2>/dev/null || echo "")
    _kb_src=$(echo "$_kb_info" | grep -o '"source": *"[^"]*"' | cut -d'"' -f4) || true
    _kb_ver=$(echo "$_kb_info" | grep -o '"text": *"[^"]*"' | cut -d'"' -f4) || true
    _kb_aosp=$(echo "$_kb_info" | grep -o '"aosp": *true') || true
    _kb_rev=$(echo "$_kb_info" | grep -o '"revoked": *true') || true
    _kb_soft=$(echo "$_kb_info" | grep -o '"softbanned": *true') || true
    _kb_exp=$(echo "$_kb_info" | grep -o '"expired": *true') || true
    # strong_ready sits near the end of the JSON (past the 512-byte head), so read
    # it from the whole file: it is the honest "DEVICE/STRONG achievable" verdict.
    _kb_strong=$(grep -o '"strong_ready"[[:space:]]*:[[:space:]]*true' "$_kb_json" 2>/dev/null) || true
    _kb_validity=unknown
    [ -f "$KSM_KEYBOX" ] && _kb_validity=$(keybox_cert_validity "$KSM_KEYBOX")

    [ -z "$_kb_src" ] && _kb_src=$(cfg_get 'keybox_provider' '')
    [ -z "$_kb_src" ] && [ "$(cfg_get 'keybox_private' 'false')" = "true" ] && _kb_src="Private"

    _apps=$(ksm_read_targets 2>/dev/null | sort -u | wc -l)
    _patch=$(ksm_get_security_patch 2>/dev/null) || _patch=""
    if [ "$KSM_FORMAT" = "json" ] && [ "${_apps:-0}" -eq 0 ]; then
      unset _problems _cf _new_desc _escaped _kb_info _kb_json _kb_src _kb_ver _kb_aosp _kb_rev _kb_soft _kb_exp _kb_strong _kb_validity _apps _patch _title _ksud _desc_root
      unset _kri_lang L_AWAIT L_ENGINE L_CONFLICT L_REVOKED L_AOSP L_NOTYET L_EXPIRED L_SOFT L_UNREC L_VALID L_MISSING
      return 0
    fi
    [ -z "$_patch" ] && _patch="-"

    # Masonic, minimal, honest. The card is KRINTEGRITY's own (the attestation
    # lodge), so it speaks as KRINTEGRITY — a clear verdict on the keystore seal plus
    # the security patch, no engine jargon, no clutter, no second "lodge".
    _lodge="KRINTEGRITY"
    if [ -f "$KSM_KEYBOX" ]; then
      if [ -n "$_kb_rev" ]; then
        _new_desc="🔑 $_lodge · $L_REVOKED · 🛡️ $_patch"
      elif [ -n "$_kb_aosp" ]; then
        _new_desc="🔑 $_lodge · $L_AOSP · 🛡️ $_patch"
      elif [ "$_kb_validity" = "not_yet_valid" ]; then
        _new_desc="🔑 $_lodge · $L_NOTYET · 🛡️ $_patch"
      elif [ -n "$_kb_exp" ] || [ "$_kb_validity" = "expired" ]; then
        _new_desc="🔑 $_lodge · $L_EXPIRED · 🛡️ $_patch"
      elif [ -n "$_kb_soft" ]; then
        _new_desc="🔑 $_lodge · $L_SOFT · 🛡️ $_patch"
      elif [ "$_kb_validity" != "valid" ]; then
        _new_desc="🔑 $_lodge · $L_UNREC · 🛡️ $_patch"
      else
        # Honesty: strong_ready means the KEYBOX is STRONG-capable (hardware, valid,
        # not revoked/expired) — NOT that the device currently PASSES STRONG. The real
        # DEVICE/STRONG verdict depends on verified-boot / RootOfTrust and Google's live
        # check (use diagnostics/integrity_tuner.sh for the ground truth). So the card
        # says "STRONG-ready", never a bare "STRONG" that would contradict a BASIC-only
        # verdict in the PI checker.
        # When Google itself has answered (features/google_check.sh), its answer leads.
        case "$(sed -n 's/.*"reason":"\([^"]*\)","confirmed":\([a-z]*\).*/\1:\2/p' "$_desc_root/webroot/json/integrity.json" 2>/dev/null)" in
          google_no_strong:*) _new_desc="🔑 $_lodge · ⚠️ Google: DEVICE ✓ STRONG ✗ · 🛡️ $_patch" ;;
          google_no_device:*) _new_desc="🔑 $_lodge · ❌ Google: DEVICE ✗ STRONG ✗ · 🛡️ $_patch" ;;
          google_none:*)      _new_desc="🔑 $_lodge · ❌ Google: BASIC ✗ · 🛡️ $_patch" ;;
          :true)              _new_desc="🔑 $_lodge · $L_VALID · 🏅 STRONG ✓ · 🛡️ $_patch" ;;
          *)                  _new_desc="🔑 $_lodge · $L_VALID${_kb_strong:+ · 🏅 STRONG-ready} · 🛡️ $_patch" ;;
        esac
      fi
    else
      _new_desc="🔑 $_lodge · $L_MISSING · 🛡️ $_patch"
    fi
    unset _lodge
  fi

  # Bind each status emoji to the word right after it with a non-breaking space
  # (U+00A0), so the root-manager card never wraps an emoji onto a line by itself
  # (owner report: "🏅"/"🛡️" left stranded at a line break). The " · " separators
  # stay ordinary spaces, so the card still wraps cleanly at those boundaries.
  _nb=$(printf '\302\240')
  for _em in '🔑' '🚨' '✅' '❌' '⚠️' '🏅' '🛡️'; do
    _new_desc=$(printf '%s' "$_new_desc" | sed "s/$_em /$_em$_nb/g")
  done
  unset _em _nb

  log_d "DESC" "New description: $_new_desc"
  cfg_set "override.description" "$_new_desc"

  _escaped=$(printf '%s\n' "$_new_desc" | sed 's|[#/&\]|\\&|g')
  sed -i "s#^description=.*#description=$_escaped#" "$_desc_root/module.prop" 2>/dev/null

  for _ksud in /data/adb/ksu/bin/ksud /data/adb/ap/bin/ksud; do
    [ -x "$_ksud" ] || continue
    "$_ksud" module config set override.description "$_new_desc" 2>/dev/null || true
  done

  unset _problems _cf _new_desc _escaped _kb_info _kb_json _kb_src _kb_ver _kb_aosp _kb_rev _kb_soft _kb_exp _kb_strong _kb_validity _apps _patch _title _ksud _desc_root
  unset _kri_lang L_AWAIT L_ENGINE L_CONFLICT L_REVOKED L_AOSP L_NOTYET L_EXPIRED L_SOFT L_UNREC L_VALID L_MISSING
}
