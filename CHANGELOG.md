# Changelog

All notable changes to this project are documented here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses [semantic versioning](https://semver.org/).

## [Unreleased]

## [1.5.0] - 2027-01-01

### Added

- Long lists load in full or with Show more: leads, visits, onboardings, tickets and alerts.
- Ending the day warns when part of the route hasn't been sent yet, and lets you keep working and try later.
- A check-in waiting on a phone with too old an app says to update, with a link to do it.

### Changed

- A shop can't be pinned from a mock location: on the visit check-in, in store details and in My store.
- A form can't be left while it is still sending.

### Fixed

- Sending owner documents again after a failed upload sends only what is left.
- Payment amounts, expense rates and quantities keep their decimals when you edit them.
- Route recording stops when you sign out, and starts again after a location error.
- The next person to sign in on a phone never sees the last one's day or team.

## [1.4.0] - 2026-12-22

### Added

- Works without a network: leads, lead details, visits, the day plan and stores open with the last loaded data and say when it was saved.
- A check-in made without a network is kept on the phone with its photo and location, shown as waiting to send, and sent when the network is back. If the CRM doesn't accept it, the app says why and lets you open it, try again or delete it.
- Half-filled forms are kept on the phone and offered back when you open them again. ID numbers, account numbers and document photos are not kept.
- A month calendar on the Leave screen, with leave days marked by status.
- Push notifications for customers. Tapping one opens My store with fresh data.
- When head office sets your password, the app asks you to choose your own before anything else.

### Changed

- Payment modes, licence forms and the lists for expenses, leave and tickets come only from the CRM. A form that can't load them says so and lets you try again.
- The number of files on an expense claim follows the CRM's setting.
- What you can see and do comes only from the permissions the CRM sends.
- Signing out deletes everything the app kept on the phone for you, and warns first if a check-in hasn't been sent.
- Check-out says it needs the network.

### Fixed

- The Reports tile shows on Home when Reports is your only field permission.
- A second check-in at a store without leaving its screen is no longer taken for the first one.

## [1.3.0] - 2026-12-22

### Added

- Leads and Opportunities tabs, with quick filters, a filter sheet, New badges, the last update and progress.
- Pick who you're working with when you start the day.
- Activities have a type, and managers can schedule them for their team. An activity alert opens it.
- Expense claims take a rate and quantity (the total is worked out), the reporting place, a bill reference and several attachments. Claims are grouped by day with claimed and approved totals.
- Tickets have a sub-topic, and can be filtered by day, who raised them and store.
- Change a store's phone or email from its screen. HO approves it before the store changes.
- Reports, with the Day plan report: days worked, distance, and stops planned and visited, by person.
- Day plan stops show as a list or as tiles, with call and directions buttons.

### Changed

- My store asks for the documents set by head office, with their number and expiry date where needed, instead of a fixed list of six. Store formats come from the CRM too.
- A document that became required after an onboarding's documents were sent is optional there.
- Messages show at the top of the screen.

### Fixed

- Sending a rejected document again no longer ends in an error.

## [1.2.3] - 2026-11-16

### Changed

- The payment forms ask for "Paid from account no." (optional, the last 4 digits are enough) and "Paid from bank", each on its own full-width line, instead of "From account" and "Bank" side by side.

## [1.2.2] - 2026-11-15

### Fixed

- My store offered the franchise fee ("Fill now", the bank details and "I have paid") while the documents were still with compliance. The fee now opens only once every document is verified: until then its tile is locked and says so, the fee row is hidden, and the fee screen explains why paying isn't open yet.

## [1.2.1] - 2026-11-15

### Fixed

- Tapping an alert about a lead that has since moved to another RCM showed an error. It now says where the lead went ("This lead is now with Bhanu."), and the earlier alerts about it are marked read.
- A lead or onboarding that isn't yours any more says so, instead of "Couldn't load… check your connection".

### Changed

- A check-in that isn't verified says why: outside the lead's area, too far from the shop, waiting for the office to confirm the site location, or no usable GPS.
- The sign-in screens no longer speak to staff or partners separately: "Enter your email or mobile number to continue.", "Enter the password for this account.", and "Ask Dava India" for a password reset or device approval.

## [1.2.0] - 2026-11-15

### Added

- Check-in fills the store address from the enquiry, and once your location is found, fills an empty address or pincode from it ("Filled from your location").

### Fixed

- A partner who had reported a payment saw that payment's amount as their franchise fee on My store. The fee and the last payment now come separately from the CRM.

### Changed

- The franchise fee is read only under the CRM's current field names.

## [1.1.9] - 2026-11-15

### Fixed

- The franchise fee screen showed "Left to pay ₹0" and hid "I have paid". Fee figures now come only from the CRM: every amount is the server's own, a fee HO hasn't set shows as not set, and figures that fail to load say so with a retry instead of showing ₹0.
- Customers now see the bank account to pay into on the franchise fee screen, once it is set in the CRM.

## [1.1.8] - 2026-11-15

### Changed

- Home's loading state is plain grey placeholder shapes in the same layout as the numbers (the Overview grid, the Today row and a list), with no labels or card colours, matching every other loading screen.
- While an update downloads, the Home banner shows the same ring with a stop button as Profile, in place of the download icon.

## [1.1.7] - 2026-11-15

### Added

- Double-tap the app version on Profile to check for an update now. A newer version starts downloading straight away; otherwise nothing happens.

## [1.1.6] - 2026-11-15

### Changed

- While an update downloads, the app version on Profile shows the percentage and a ring with a stop button; tapping it stops the download.

### Fixed

- Push notifications that arrived after Android had stopped the app in the background were dropped. Android now sets up Firebase when a push wakes the app, so they show.

## [1.1.5] - 2026-11-15

### Added

- The app sends the phone's hardware ID (Android ID / iOS vendor ID) when signing in and registering for push, so the CRM can block a phone even after the app is reinstalled.

### Changed

- When the CRM blocks the account or the phone, the app signs out and shows why.
- Home's loading state has the same layout as the loaded numbers: the Overview cards and Today tiles with placeholder numbers, then placeholder rows.

## [1.1.4] - 2026-11-15

### Fixed

- The app never found new versions: GitHub serves `version.json` as a binary download, which the check read as "no update". Versions before 1.1.4 can't update themselves; install 1.1.4 from the release page once.

### Added

- The app version on Profile shows the update's state: Update when a new version is out, a ring with the download percentage, then Install. The Home banner shows the same.

## [1.1.3] - 2026-11-15

### Fixed

- Push notifications arrived silently in Android's default channel. They now come on the app's own Alerts channel, so they pop up with sound and show a white "ff" in the status bar.

## [1.1.2] - 2026-11-15

### Added

- Push notifications on Android through Firebase: new leads, approvals, payments and reminders arrive on the phone, and tapping one opens its screen.

### Changed

- Updates download quietly in the background each time the app opens, then the update screen opens ready to install. Nothing shows when offline or if a download fails.
- The bottom bar shadow is lighter: a hairline with a faint shadow.

## [1.1.1] - 2026-11-15

### Changed

- Bottom bars (the tab bar and form buttons) have a soft shadow and a faint hairline, so content scrolling underneath stays separate.
- The splash is the logo on the page colour with three pulsing dots; the phone's launch screen uses the same colour.

### Fixed

- The keyboard covered the form's button (Sign in, Save, Add lead). The button now sits on top of the keyboard, and a focused field keeps its label in view.
- On Android 14 and older the status bar had a grey band over the app; it's now transparent with icons that match the theme.

## [1.1.0] - 2026-11-15

### Added

- Field users can add walk-in and referral leads.
- Day and time pickers in the app's own style: a month grid and an hour, minute and am/pm wheel. New times start in working hours, and times outside the allowed range are refused.

### Changed

- Opening an alert slides its lead, onboarding, ticket, claims or leave screen in over the current one, so Back returns to the alert. It opens at once and is marked read in the background. A double tap opens it once.
- Screens keep their content while live updates refresh them, instead of briefly showing the loading skeleton again. A lead or onboarding opened again within a minute shows at once.
- Messages appear in a compact toast near the bottom, above the tab bar or the form's button. No toast while the alerts inbox is open, and "Mark all read" sits under the inbox header.
- Lead and onboarding details from Home slide in over Home instead of switching tabs.
- Check-out asks for a summary, and the owner step needs a 10-digit mobile. UTRs follow the bank rule (10 to 22 letters or digits; spaces and hyphens are ignored).

### Fixed

- Check-out on a lead that had already moved on did nothing; it now closes the visit.
- The date picker showed empty boxes in place of its arrows.
- A save the server refused for a reason with no field on the form failed silently; it now shows a toast.
- Route tracking kept resending points the server had refused.

## [1.0.0] - 2026-11-14

### Added

- Sign-in with device binding and offline session restore.
- Home screen with lead counts.
- Bottom tabs built from the signed-in user's permissions, with Profile as a tab and alerts behind the bell on Home.
- Profile with contact details, app version, device ID and sign out.
- Custom icon set generated from SVG files.
- Light and dark themes.
- CI checks, and a release workflow that publishes signed APKs to GitHub Releases.
- Home counters as gradient cards with icons, aligned to the bottom when labels wrap.
- Data refreshes when the app returns to the foreground, every few minutes while open, and when a server event arrives.
- App icon for Android and iOS, generated from vector outlines, and the same logo inside the app.
- Montserrat as the app font, bundled with the app.
- Location, camera, photo, notification and install permissions declared for the coming features.
- Sign-in with email or mobile; enquirers sign in with their mobile and a code to track their application.
- Leads tab with search, status filters and a lead detail page with contact, call centre notes, details, onboarding and timeline.
- Today's visits on Home, and Home counts that open Leads on the matching list.
- Lead actions: call, log a call, notes, status changes and closing with a reason, editing, reassigning and adding leads.
- Check-in records the proposed store location (address, landmark, pincode, pin), shown on the lead.
- Visits tab with scheduling, rescheduling, cancelling, GPS check-in with photo and site assessment, and check-out.
- Lead page shows every field the CRM does (stage and time in it, campaign, RCM and territory, calls made, consent, timeline, all sources) and a map of the lead and the proposed store with directions.
- My day on Home: start and end the working day with GPS; the route is recorded in the background while the day runs and synced in batches.
- Expenses and Leave, opened from Home: claims with receipts submitted for approval, leave requests with days taken this year.
- Day plan: pick today's live stores and leads, see them numbered on a map with directions, and open each one.
- Store visits: check in at a live store with GPS, raise tickets while there, and check out with a summary and feedback.
- Tickets: raise a store's product, billing software, dispatch or accounts problem with a photo, and follow the CRM's updates.
- Calendar: a month with every visit, callback, follow-up, planned day, leave and your own scheduled activities; activities can be tied to a lead.
- Live alerts: while the app is open it checks for new alerts every 15 seconds, refreshes only what each one touched, and shows a toast that opens it. The customer screen does the same for updates on their application.
- Push notifications, built in and switched off until the Firebase settings are added: the phone registers after sign-in, a tapped push opens the right screen, and signing out stops pushes to that phone.
- In-app updates on Android: the app checks GitHub Releases at launch and every 6 hours, opens the update screen once for each new release and keeps offering it on Home and Profile. The APK downloads with progress, is checked against the release's SHA-256 and handed to the installer, asking once for permission to install.
- Google Maps in the app, with the key kept out of git and passed to release builds from a repository secret.

### Changed

- Renamed to Davaindia Field Force: package and bundle ID `com.gitcs.davaindia.ff`, an "ff" mark in the icon, splash and in-app logo, and the APK is now `davaindia-ff-android.apk`.
- In-app logo: the davaindia word with "FIELD FORCE" under it, replacing the ff mark and "GENERIC PHARMACY".
- Home rebuilt from the dashboard: overview, needs attention, today, the lead-to-billing strip and recent leads; leads and onboarding boards; alerts inbox with an unread badge; pinned page headers.
- Loading states show placeholder shapes in the layout of the content instead of text.
- Sideways rows (Today, the lead-to-billing strip, lead filters, board tabs) run to the screen edges and fade out on the side that has more to scroll.
- Profile moved into the bottom tabs; alerts open from the bell on Home.
- Requires Flutter 3.50; Material widgets come from the material_ui package.
- Coordinates come only from the phone's GPS: the store pin on check-in is where you stand, never picked by hand.
- The Day plan, Calendar, Tickets, Expenses and Leave tiles on Home are one sideways row that fades at the edge with more to scroll.
- Messages show as the app's own toast at the top of the screen (success, error or info, announced to screen readers) instead of the system snackbar.
