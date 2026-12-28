# Work Time (iOS)

A simple time clock app with Siri support. Pay periods run Sunday through Saturday.

## What it does
- **Siri commands:**
  - "Hey Siri, clock me in with Work Time"
  - "Hey Siri, clock me out with Work Time"
  - "Hey Siri, log standby with Work Time" (Siri asks how many hours)
  - "Hey Siri, what's my paycheck in Work Time"
  - "Hey Siri, copy my hours in Work Time" (this week) or "…copy my hours for last week in Work Time." Siri copies a day-by-day list of clock-in and clock-out times to the clipboard, ready to paste. The Pay Periods tab has a Copy Hours List button too.
- **Clock tab:** shows a big clock in/out button, a live shift timer, today's hours, and this pay period's estimated pay.
- **Pay Periods tab:** go back and forth between weeks. Tap any day to add, edit, or delete shifts, set standby hours, or add a note.
- **Pay:** hourly rate, with overtime at 1.5x for hours over 40 in each Sun–Sat week. You can change all of these in Settings. An optional deductions % gives a rough take-home estimate.
- **Standby:** tracked separately. It isn't counted in pay or overtime.
- **Backup:** export a backup to Files, and restore from it.

## Build it on GitHub
1. Create a new **private** repo on GitHub and upload everything in this folder, including the hidden `.github` folder. Keep the folder structure as it is.
2. Every push to `main` runs the **Build iOS App** workflow. You can also start it by hand from the Actions tab with **Run workflow**.
3. When it finishes, open the run and download the **WorkTime-unsigned** artifact. It's a zip that holds `WorkTime-unsigned.ipa`.
4. Sign and install that IPA with your sideloading tool (Sideloadly, ESign, Feather, etc.) using your developer certificate.

### Optional: let GitHub sign it for you
Add these under repo **Settings → Secrets and variables → Actions**:

| Secret | What it is |
|---|---|
| `IOS_P12_BASE64` | Your signing certificate .p12, base64 encoded (`base64 -i cert.p12 \| pbcopy` on a Mac) |
| `IOS_P12_PASSWORD` | The .p12 password |
| `IOS_PROFILE_BASE64` | Your .mobileprovision, base64 encoded |

With these set, the workflow also produces a **WorkTime-signed** artifact. If the profile is for one specific App ID, the app uses that bundle ID. If it's a wildcard profile, the app uses `com.jamesw.worktime`. A development or ad-hoc profile must include your iPhone's UDID.

## After installing
1. Open the app once so iOS registers its Siri commands.
2. Siri commands for apps must include the app name ("…with Work Time"). To say just **"Hey Siri, clock me in"**, open the Shortcuts app and create a shortcut named **Clock me in** that runs Work Time's **Clock In** action. Do the same for "Clock me out," "Log standby," and "What's my paycheck."

## Notes
- A shift counts toward the day and week it **started** in. An overnight shift that starts Saturday counts in that week.
- Data is stored on the phone only. Use Export Backup now and then.
- Your old web app's data can't be imported. It lived in Safari's storage.
