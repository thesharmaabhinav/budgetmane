# Spike: SMS notification listener (Story 3.8)

This spike checks the parts of AD-9 that only a device can prove: that SMS apps post
bank SMS as `MessagingStyle` notifications whose incoming messages carry the sender
header as the sender `Person`, what the notification title looks like for a DLT
header, how `Notification.when` behaves on a re-post, and that the listener
component toggle in `recoverListener()` rebinds the listener without losing
notification access.

**Gate (Shiva, 2026-10-21):** the code is built to the spine now; spike results only
add `kind: title` cases to `test/fixtures/sender_normalisation.yaml`. The story stays
in review until the real-phone results below are in. A finding that contradicts AD-9
(the `MessagingStyle` contract, or the toggle not rebinding) stops development and
raises a correct-course on AD-9 instead of a code workaround.

**Split:** the agent runs the emulator part; Shiva runs the real phone and the OEM SMS
app with the debug spike mode and pastes the log into this file.

## Spike mode

Debug builds of the `fdroid` flavor log every notification of the **default SMS
package** (and nothing else) under the tag `BudgetManeSpike`
(`android/app/src/notify/kotlin/com/budgetmane/app/notify/SpikeLog.kt`). Bodies are
logged as lengths only. A title or sender name is logged only when it normalises to a
valid `senderKey` (a DLT header such as `VM-HDFCBK-T`); anything else, such as a saved
contact name or a phone number, is logged as `<redacted len=N>`, and a `Person` key only
as `<set>`. Release builds log nothing (`BuildConfig.DEBUG` is false and R8
removes the calls).

Each post logs: API level, package, `sbn.key`, `EXTRA_TEMPLATE` (the style class),
group-summary flag, `when`, `postTime`, the title, and, for a `MessagingStyle`,
`style.user` and every message's sender `Person` (`name`, `key`, or `null`, redacted as
above) and timestamp. The listener also logs `listener connected=true|false`, and
`recoverListener()` logs its outcome (`toggled`, `connected`, `notEnabled`,
`tooSoon`, `rateLimited`).

### Running it

```sh
flutter build apk --debug --flavor fdroid
adb install -r build/app/outputs/flutter-apk/app-fdroid-debug.apk
# Grant notification access: open the app, You tab, "Debug: open SMS capture
# settings" (debug builds only), and allow BudgetMane. Or, on API 26+:
adb shell cmd notification allow_listener com.budgetmane.app/com.budgetmane.app.notify.BankSmsListener
adb logcat -s BudgetManeSpike
```

Then receive a bank SMS (a real one on a phone; `adb emu sms send <sender> "<text>"`
on an emulator), receive a second one from the same sender while the first is still
unread (the re-post), open the conversation, and lock and reboot the phone.

### Toggle and gap test

adb's shell may not change our component state on recent images
(`SecurityException: Shell cannot change component state`), and `recoverListener()`
toggles only after 10 s disconnected and at most once a minute. Debug builds of notify
flavors therefore include a spike trigger (`src/notifyDebug/.../DebugHooks.kt`; profile
and release compile a no-op from `src/notifyNonDebug/`, and the release APK has no trace
of it) that runs the same `NotifyRuntime.toggleListener()` without the guard:

```sh
# Back to back, as recoverListener() does.
adb shell am broadcast -a com.budgetmane.app.debug.FORCE_RECOVER -p com.budgetmane.app
# Gap test: disable, wait 10 s (the package-change broadcast lands), then enable.
adb shell am broadcast -a com.budgetmane.app.debug.FORCE_RECOVER -p com.budgetmane.app --el gapMs 10000
adb shell settings get secure enabled_notification_listeners
adb shell dumpsys notification | grep 'BankSmsListener} (user 0)'   # bound?
adb logcat | grep -E 'BudgetManeSpike|NotificationListeners'
```

## Device matrix

All emulator runs: 2026-10-21, debug `fdroid` APK with the amended `SENDTO smsto`
`<queries>` entry, Google Messages made the default SMS app (role holder on API 29+,
`sms_default_application` on API 24), access granted from adb, messages from
`adb emu sms send VM-HDFCBK-T ...` and `VM-SBIINB-S ...`. The APK was uninstalled
after each run.

| Device / image | API | SMS app (default) | Capture | Back-to-back toggle | Gap test (10 s) |
|---|---|---|---|---|---|
| Emulator `api24_x86_64` (google_apis) | 24 | Google Messages | works | access kept, binding kept, capture continues | no effect: access kept, still bound, capture continues |
| Emulator `api35` (google_apis) | 35 | Google Messages | works | access kept, binding kept, capture continues | binding died and was not rebound; settings entry still present after 60 s; capture stops |
| Emulator `api36` (google_apis) | 36 | Google Messages | works | access kept, binding kept, capture continues | binding died and was not rebound; settings entry present after 60 s, gone about a minute later in one run; capture stops |
| Emulator `Medium_Phone_API_37.0` (google_apis_playstore) | 37 | Google Messages | works | access kept, binding kept, capture continues | access revoked at once (settings entry removed), unbound; capture stops |
| Real phone, Google Messages | 33+ | Google Messages | **pending (Shiva)** | | |
| Real phone, OEM SMS app | 33+ | OEM | **pending (Shiva)** | | |

The real-phone part also covers: the conversation open when the SMS arrives (expected
missed: most SMS apps post no notification then; paste covers it), and a reboot (the
listener reconnects, or `recoverListener()` on the next app start rebinds it).

## Emulator results

### Finding 1: `SMS_DELIVER` `<queries>` did not work; resolved by the AD-9/AD-10 amendment

With the original spine's manifest (only an `SMS_DELIVER` `<queries>` intent), API 36
logged `AppsFilter: interaction: ... com.budgetmane.app -> ...
com.google.android.apps.messaging BLOCKED`, `getDefaultSmsPackage()` returned null and
every post was discarded. Package visibility skips receivers of protected broadcasts
when matching `<queries>` intents, and `SMS_DELIVER` is one. The approved correct-course
(2026-10-21) replaced it with `<intent><action android:name="android.intent.action.SENDTO"/><data android:scheme="smsto"/></intent>`
(every default SMS app declares that activity). With it, capture works on API 24, 35, 36
and 37 (matrix above). The Gradle check and the mutation test now require that entry.

### Finding 2: the `MessagingStyle` contract holds (matches AD-9)

On every image, bank SMS posts are `MessagingStyle`
(`template=android.app.Notification$MessagingStyle`). `style.user` is
`{name="You", key=null}`; every incoming message's sender `Person` is
`{name="<raw header>", key=null}`, never null and never equal to `style.user`. Each
message keeps its own timestamp across re-posts.

- Title and sender name for a non-contact DLT header are the raw header as received:
  `VM-HDFCBK-T`, `VM-SBIINB-S`, `VMHDFC` (the title forms are in the shared vector as
  `kind: title`).
- Re-post: a new SMS from the same sender re-posts the same `sbn.key` with all earlier
  messages again; `when` becomes the newest message's timestamp, `postTime` the post
  time. The seen-set key `(address, body, receivedAtMs)` stores each message once.
- Google Messages also posts a group summary (`summary=true`, title null) and,
  sometimes, a separate `BigTextStyle` notification with a null title; both are skipped.

### Finding 3: the toggle is safe on a live binding; its rebind of a dropped binding is unproven

- **Back to back** (disable then enable within milliseconds, as `recoverListener()`
  does): on all four images access is kept and the listener stays bound. The system
  processes the package change after the enable and logs
  `enabling notification listener ... Not registering ... is already bound`; no
  disconnect or reconnect happens and capture continues. So the toggle never harms a
  healthy listener.
- **Gap test:** a disable that lasts until the system handles the package change kills
  the binding (`binding died`, `disabling notification listener`). On API 35 and 36 the
  listener is not rebound after the enable, although the settings entry lingers (on
  API 36 it disappeared about a minute later in one run); on API 37 access is revoked
  at once. On API 24 the gap has no effect. This confirms the hazard AD-9 guards
  against: the enable must stay back to back, in a `finally`.
- **Not shown:** that a back-to-back toggle **rebinds a listener whose binding the system
  dropped while access stayed granted** (the case `recoverListener()` exists for). No
  image produced that state from adb: the only way to drop the binding was the gap
  test, which also disables the listener inside the notification service, and a
  back-to-back toggle from there did not rebind it on API 36. AD-9's "Proof" line
  (the rebind on API 24–36) therefore stays open; it needs a real phone where an OEM
  battery manager or a reboot drops the binding, checked with `listener connected=`
  lines and `recoverListener outcome=toggled` from the app's resume path.

## Real-phone results

_Pending: paste the `adb logcat -s BudgetManeSpike` output and the answers below._

Per SMS app and API level, record:

1. Do bank SMS use `MessagingStyle` (`template=android.app.Notification$MessagingStyle`)?
2. The sender `Person` name and the title for a DLT header (for example `VM-HDFCBK-T`,
   `HDFCBK`, or a saved contact name). Each form goes into the shared vector as a
   `kind: title` case.
3. Does any incoming message have a `null` sender, or one equal to `style.user`?
4. How do `when` and `postTime` change when the notification is re-posted?
5. Restricted settings: on a sideloaded install on Android 13+, was notification access
   greyed out until "Allow restricted settings" was used from app info?
6. Reboot: did `listener connected=true` appear after boot without opening the app?
