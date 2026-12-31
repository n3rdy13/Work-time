# Work Time (iOS)

A simple time clock app with Siri support. Pay periods run Sunday through Saturday.

## What it does
- **Siri commands:**
  - "Hey Siri, clock me in with Work Time"
  - "Hey Siri, clock me out with Work Time"
  - "Hey Siri, log standby with Work Time" (Siri asks how many hours)
  - "Hey Siri, what's my paycheck in Work Time"
  - "Hey Siri, copy my hours in Work Time" (this week) or "…copy my hours for last week in Work Time." Siri copies a day-by-day list of clock-in and clock-out times to the clipboard, ready to paste. The Pay Periods tab has a Copy Hours List button too.
- "Hey Siri, make my timesheet in Work Time" opens the filled-in timesheet. On a Saturday it shows this week; on any other day it shows last week. You can also say "…for this week" or "…for last week," or tap **Make Timesheet** in the Pay Periods tab. Share it to print, save to Photos, or send it.
- **Clock tab:** shows a big clock in/out button, a live shift timer, today's hours, and this pay period's estimated pay.
- **Pay Periods tab:** go back and forth between weeks. Tap any day to add, edit, or delete shifts, set standby hours, or add a note.
- **Pay:** hourly rate, with overtime at 1.5x for hours over 40 in each Sun–Sat week. You can change all of these in Settings. An optional deductions % gives a rough take-home estimate.
- **Standby:** tracked separately. It isn't counted in pay or overtime. On the timesheet it goes in the STANDBY column and isn't added to the totals.
- **Live Activity:** starts when you clock in (in the app or with Siri) and ends when you clock out. It shows the day's worked time and first clock-in on the Lock Screen, in the Dynamic Island and in CarPlay. Apple ends a Live Activity after 8 hours, so a second card is scheduled to take over 5 minutes before that. Opening the app during a shift restarts the 8 hours.
- **Hours This Week widget:** clocked in or out, hours this week, and hours left before overtime. Add it to the Home Screen, or to CarPlay in iPhone Settings → General → CarPlay → your car.
- **Rounding:** times are rounded to the nearest 15 minutes for hours, pay, the hours list and the timesheet (1–7 minutes rounds down, 8–14 rounds up). Settings can switch this to always round up, or turn it off. Actual clock times are always kept.
- **Holiday pay:** set holiday hours on any day. They go into that day's total on the timesheet and are paid at the regular rate, without counting toward overtime.

## Timesheet
The form is a photo of the paper form, with the header and signature already on it. Because it has a signature and personal details, it is **not** in this repo. Load it once in the app under Settings → Timesheet (from Photos or Files), and it stays on the phone.

The app types the week's entries in blue Liberation Sans, using the same font, color and positions as earlier sheets. Time In is the first clock-in of the day and Time Out is the last clock-out. Any time between shifts goes in Less Lunch. The header (customer, report-to, name) is part of the photo, so changing it means replacing the image.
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

## Widget extension
The app needs iOS 26 or later. The widget extension shares data through the App Group `group.junweifu.top`, set in `Shared/SharedGroup.swift`; every shared key starts with `worktime.`. Only this week's shifts, the rounding setting and the overtime limit are shared, never pay. When signing, keep extensions/plugins, and keep the widget's bundle ID starting with the app's.
