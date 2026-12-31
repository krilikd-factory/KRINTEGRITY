#!/bin/sh
# The Check button of the Play Integrity checker: found and pressed when uiautomator sees only
# system windows and when the ROM refuses event injection to the shell uid.
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail() { echo "FAIL google_tap: $*"; exit 1; }
pass() { echo "PASS google_tap: $*"; }
mkdir "$T/bin"
cat > "$T/top.txt" <<'X'
TASK com.android.systemui id=1
  ACTIVITY com.android.systemui/.Other 11aa pid=9
    View Hierarchy:
      DecorView@1[Other]
        android.widget.Button{1a VFED..C.. ........ 1200,10-1240,90 #7f0a0001 app:id/check_btn}

TASK gr.nikolasspyr.integritycheck id=2
  ACTIVITY gr.nikolasspyr.integritycheck/.MainActivity 22bb pid=10
    Local Activity 22bb State:
      mResumed=true
    View Hierarchy:
      DecorView@2[MainActivity]
        android.widget.LinearLayout{2a V.E...... ........ 0,0-1240,2700}
          android.widget.FrameLayout{2b V.E...... ........ 0,120-1240,2700 #1020002 android:id/content}
            android.widget.LinearLayout{2c G.E...... ........ 0,0-1240,300 #7f0a0009 app:id/hidden}
              android.widget.Button{2d VFED..C.. ........ 0,0-100,100 #7f0a0002 app:id/hidden_btn}
            android.widget.LinearLayout{2e V.E...... ........ 40,400-1200,1600 #7f0a0003 app:id/card}
              android.widget.ImageView{2f V.ED..... ........ 20,30-80,90 #7f0a0004 app:id/strong_integrity_icon}
              com.google.android.material.button.MaterialButton{30 VFED..C.. ........ 60,1000-1100,1140 #7f0a0005 app:id/check_btn}
    Looper (main, tid 2) {1}
      android.widget.Button{31 VFED..C.. ........ 0,0-9,9 #7f0a0006 app:id/late_btn}
X
cat > "$T/bin/uiautomator" <<X
#!/bin/sh
for f; do :; done
echo '<hierarchy><node package="com.android.systemui" clickable="true" text="x" bounds="[1200,0][1240,90]"/></hierarchy>' > "\$f"
X
printf '#!/bin/sh\ncat "%s"\n' "$T/top.txt" > "$T/bin/dumpsys"
printf '#!/bin/sh\necho "$*" >> "%s"\n' "$T/taps" > "$T/bin/input"
printf '#!/bin/sh\nexit 0\n' > "$T/bin/sleep"
chmod +x "$T/bin/"*
PATH="$T/bin:$PATH"
SRC="$ROOT/diagnostics/integrity_tuner.sh"
fn() { sed -n "/^$1() {/,/^}/p" "$SRC"; }
PXRAW="$T/px";  UIXML="$T/ui.xml"; UILINES="$T/lines"; UI_VIEWS=0; PI=gr.nikolasspyr.integritycheck
log() { echo "$*" >> "$T/log"; }
for f in limit checker_on_top px_capture px_classify dump_layout view_nodes dump_views inject dump_ui bounds_center node_center find_check; do
  body=$(grep -E "^$f\(\) \{.*\}\$" "$SRC" || fn "$f"); [ -n "$body" ] || fail "no function $f"; eval "$body"
done
as_shell() { eval "$1"; }

dump_ui "$PI" || fail "the app window was not found"
[ "$UI_VIEWS" = 1 ] || fail "the View tree was not used"
[ "$(find_check)" = "620 1590" ] || fail "wrong Check position: $(find_check)"
[ "$(node_center strong_integrity_icon)" = "90 580" ] || fail "wrong icon position"
grep -q 'hidden_btn\|late_btn\|systemui' "$UIXML" && fail "nodes outside the visible app window"
pass "the button is found without uiautomator"

inject "tap 1 2" || fail "tap failed"
[ "$(cat "$T/taps")" = "tap 1 2" ] || fail "a working shell tap must be sent once"
: > "$T/taps"
as_shell() { echo "java.lang.SecurityException: Injecting input events requires INJECT_EVENTS"; return 1; }
inject "tap 3 4" || fail "no root retry"
[ "$(cat "$T/taps")" = "tap 3 4" ] || fail "the root retry was not sent"
: > "$T/taps"
as_shell() { echo "java.lang.SecurityException"; return 0; }
inject "tap 5 6"; [ "$(cat "$T/taps")" = "tap 5 6" ] || fail "an exception with exit code 0 was taken as a tap"
pass "a refused shell tap is repeated as root, exactly once"

dump_ui com.absent.app && fail "an absent app was reported as visible"
UI_VIEWS=0; dump_ui com.absent.app && fail "an absent app was reported as visible"
pass "another app on top is never taken for the checker"
mk() { python3 - "$T/screen" "$1" <<'P'
import struct,sys
W,H=1272,2772; c={'wait':(255,216,25),'pass':(76,175,80),'fail':(244,67,54),'none':(18,18,18)}[sys.argv[2]]
b=bytearray(bytes((18,18,18,255))*(W*H))
for y in (.4462,.5143,.5823):
    cy=round(y*H); cx=round(.2266*W)
    for yy in range(cy-55,cy+56):
        b[(yy*W+cx-55)*4:(yy*W+cx+56)*4]=bytes(c+(255,))*111
open(sys.argv[1],'wb').write(struct.pack('<IIII',W,H,1,0)+b)
P
}
# The standalone script, start to end: opens the app, presses Check, reads the marks.
bash "$ROOT/scripts/make-check-script.sh" "$T/run.sh" >/dev/null || fail "standalone script not built"
printf '#!/bin/sh\necho 0\n' > "$T/bin/id"
printf '#!/bin/sh\nexit 1\n' > "$T/bin/su"
printf '#!/bin/sh\nexit 0\n' | tee "$T/bin/pm" "$T/bin/am" "$T/bin/wm" "$T/bin/cmd" >/dev/null
mk pass; mv "$T/screen" "$T/screen.pass"; mk wait
cat > "$T/bin/screencap" <<X
#!/bin/sh
grep -q '^tap' "$T/taps" && cat "$T/screen.pass" || cat "$T/screen"
X
printf '#!/bin/sh\nexec /bin/sleep 0.05\n' > "$T/bin/sleep"
cat > "$T/bin/uiautomator" <<X
#!/bin/sh
for f; do :; done
m=Unknown; grep -q '^tap 636 1846' "$T/taps" 2>/dev/null && m=Pass
{ echo '<hierarchy><node resource-id="$PI:id/check_btn" package="$PI" bounds="[100,1520][1140,1660]"/>'
for i in basic device strong; do echo "<node resource-id=\"$PI:id/\${i}_integrity_icon\" package=\"$PI\" content-desc=\"\$m\" bounds=\"[0,0][9,9]\"/>"; done; echo '</hierarchy>'; } > "\$f"
X
cat > "$T/top.txt" <<X
  ACTIVITY $PI/.MainActivity 22bb pid=10
    View Hierarchy:
      DecorView@2[MainActivity]
        android.widget.FrameLayout{2b V.E...... ........ 0,0-1272,2772 #1020002 android:id/content}
          android.widget.ImageView{2f V.ED..... ........ 233,1182-343,1292 #7f0a0004 app:id/basic_integrity_icon}
          android.widget.ImageView{2f V.ED..... ........ 233,1371-343,1481 #7f0a0004 app:id/device_integrity_icon}
          android.widget.ImageView{2f V.ED..... ........ 233,1559-343,1669 #7f0a0004 app:id/strong_integrity_icon}
          android.widget.Button{30 VFED..C.. ........ 506,1792-766,1900 #7f0a0005 app:id/check_btn}
X
chmod +x "$T/bin/"*; : > "$T/taps"
out=$(KCHECK_TMP="$T" KCHECK_OUT="$T/out" sh "$T/run.sh" 2>&1) || fail "standalone run: $out"
case "$out" in *"BASIC: Pass   DEVICE: Pass   STRONG: Pass"*) ;; *) fail "standalone verdict: $out" ;; esac
[ "$(grep -c '^tap 636 1846' "$T/taps")" = 1 ] || fail "Check must be pressed once"
pass "the standalone script opens the checker, presses Check and reads the marks"

# Nothing can describe the screen, but the three marks are there by colour (values from a real phone).
cat > "$T/bin/screencap" <<X
#!/bin/sh
cat "$T/screen"
X
printf '#!/bin/sh\nexit 1\n' > "$T/bin/uiautomator"
printf '#!/bin/sh\necho "topResumedActivity=ActivityRecord{1 u0 %s/.MainActivity}"\n' "$PI" > "$T/bin/dumpsys"
chmod +x "$T/bin/"*
mk wait; UI_VIEWS=0; dump_ui "$PI" || fail "the known layout was not used"
[ "$UI_VIEWS" = 2 ] && [ "$(find_check)" = "636 1846" ] || fail "layout position: $(find_check)"
[ "$(px_classify 300 1614)" = wait ] || fail "the yellow mark was read as an answer"
mk none; UI_VIEWS=0; dump_ui "$PI" && fail "a screen without the marks must never be tapped"
pass "without any dump the button is found by the real layout, and yellow is not Fail"

# A uiautomator that never returns must not hold the check.
printf '#!/bin/sh\nexec /bin/sleep 60\n' > "$T/bin/hang"; chmod +x "$T/bin/hang"
_t=$(date +%s); limit 1 hang; [ $(( $(date +%s) - _t )) -le 5 ] || fail "no time limit"
pass "a hung command is cut off"
echo "ALL GOOGLE TAP TESTS PASSED"
