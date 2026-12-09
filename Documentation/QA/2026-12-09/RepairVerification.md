# Tata functional repair verification

December 9, 2026. Xcode 26.3, Debug, iPhone 15, Tata QA, iOS 26.3.1 (23D8133). Each runner resolved the simulator by name. The device identifier was 474A1549-27FE-4AF3-AA14-5A68419A9643.

The original steps and failure screenshots are in [the functional audit](FunctionalAudit.md). The UI tests used the existing QA artist to browse the hosted community. Testers canceled hosted publication, messaging, reporting, blocking and deletion actions. Private imports, comments on a private film, drawing edits and unsent text were local. Prices and credits in the payment cases came from the Xcode StoreKit configuration.

## Purchase recovery

The original isolated installation retained its old ledger and outstanding 400-Diamond transaction. On opening the repaired wallet, the balance reached 113,100 without another checkout. An independent read of that account's ledger counted eight distinct Xcode transactions, eight credits and zero pending intents. The previous ledger held seven credits totaling 112,700. The new 400-Diamond entry was the only difference in the credit amounts. A later cold launch and independent reread still found eight entries, 113,100 Diamonds and zero pending intents. [Recovered balance](RepairEvidence/RecoveredWallet.png)

When the original payment username is absent, the app looks up the verified unfinished transaction by transaction identifier and checks its product, environment, bundle and signed purchase token. It verifies the local receipt and atomically records the credit against the account's original intent before finishing the StoreKit 1 transaction.

The second isolated wallet began at 112,700 with seven credits. The app confirmation and system payment-sheet cancellations left its balance unchanged. The first new 400-Diamond purchase was interrupted by terminating the app at the native success alert, then cold-launching it and reopening Wallet. It credited exactly 400 and the test continued through the remaining six packs. The final cold launch restored 225,400 Diamonds and exposed the latest 63,700 entry in Recent activity. An independent ledger read found fourteen distinct Xcode transactions and zero pending intents, an increase of seven entries totaling 112,700. [Native success alert before terminating Tata](RepairEvidence/NativePurchaseInterruption.png)

A third, initially empty installation used the final native checkout test. Before Xcode activated its local catalog, a standalone test launch kept Buy unavailable. Running the matching scheme in Xcode loaded the fixture. After checkout, interruption, relaunch and all seven packs, the new ledger contained exactly seven different Xcode transactions for 400, 800, 2,450, 5,150, 10,800, 29,400 and 63,700 Diamonds. It held 112,700 Diamonds and zero pending intents. The final test exercised the native dialogs without the previous StoreKit Test dialog-suppression error.

## Profile, Studio and moderation

| Original issue | Retest |
| --- | --- |
| Saved opened the leading artwork | On Works, tapping the physical center of Saved selected that chip. The collections case also opened marked items and returned to the selected collection. [Selected Saved chip](RepairEvidence/SavedSelected.png) |
| Erasing the last mark still permitted publication | On a square white canvas, draw a rose ink dot, undo, redo, hide and restore the layer, then erase at the original coordinates. The original paper pixels returned and Continue was disabled. The editor and final publication guard use the composited visible artwork. |
| Unconfirmed follow counts appeared as zero | In an isolated profile, both counts showed unavailable before the full relationship read. Completing that read displayed one follower and one following. Three hosted artist profiles also matched their expected counts. |
| Report history and withdrawal were missing | Settings opened Reported content and loaded the QA artist's list. The report form disabled submission for an empty reason, enabled it after text entry and closed on Cancel. The block and delete-account confirmations were canceled. On Tata QA, a separate local response fixture exposed one open and one reviewed report. Cancel kept both. Confirm removed only the open report after the response. Reopening kept the reviewed row. |

The database replay used an isolated in-memory PostgreSQL engine with the project's report table, visibility functions, existing owner policies and new withdrawal policy. It verified the open report receipt, restoration of visibility, rejection of a second withdrawal, the ability to report again, account isolation and retention of moderator decisions and protection of a newly filed report from an older withdrawal request. Tata subsequently deployed [withdraw_open_reports.sql](../../../supabase/migrations/20261209030738_withdraw_open_reports.sql). The hosted verification used read-only checks of the grants, row-level policy and migration history.

## Inbox

The Sketch circle test typed a unique marker, captured the composer value, navigated back and reopened the circle. The original text was present and Send remained available. A separate direct-thread case selected a photo through Photos, entered text, visited another conversation, returned and verified the attachment and text. It removed both afterwards. Neither case pressed Send.

A separate isolated installation reused the production conversation components and storage with local-only data. After relaunch, text and a picture returned to their original account and thread. Another account could not see them. A separate case interrupted cleanup after durable outbox insertion. Relaunch showed exactly one unsent item and an empty composer. In a 40-message history, the 41st appended message followed the visible end. After scrolling up, appending message 42 kept the previously visible row within three points of its original screen position.

The action tray now offers Voice preview and Video preview. Both opened a screen labeled “Only on this iPhone” and Close preview returned to the same conversation. The video case opened the native camera permission prompt and exercised the simulator’s camera-unavailable path. Physical microphone capture, camera switching and peer transport were outside the simulator run.

## Films

The search test selected Cobalt coast and checked the visible title and Poster only label. The paging test verified a forward swipe, backward swipe and the full-height poster. The share test tapped the center of Share film on Kitchen dance break and detected the native activity interface. It stopped before choosing a destination.

The private-film retest chose the same QA MP4 in Files, opened and dismissed its publication form, paused, sought, resumed, muted, saved a local comment and closed the sheet. Its original title stayed visible. Reopening its comments displayed the saved text, and Share opened the system activity interface. An independent second case selected the previously imported film from search and repeated the comment and share checks. The hosted film report form opened and closed on Cancel. [Private film after closing comments](RepairEvidence/PrivateFilmAfterComments.png)

## Run records

| Xcode result bundle | Passed | Failed | Interpretation |
| --- | ---: | ---: | --- |
| extraWalletRepair1.xcresult | 1 | 0 | Recovery of the original interrupted transaction. |
| extraRepairRoutes1.xcresult | 9 | 2 | The first film change still lost the private selection. A chat test looked for placeholder text after restoring a populated composer. |
| extraRepairRoutes2.xcresult | 6 | 1 | The stable composer identifier passed. Film search, paging and sharing passed. The private import test left the native Files view before its QA thumbnail became available. |
| offlineRepair1.xcresult | 5 | 0 | Isolated conversation persistence, outbox interruption, incoming messages, count loading and report management. |
| extraRepairFilmFinal.xcresult | 3 | 0 | Native file import, returning from private comments, reopening via search, sharing and the hosted report entry. |
| offlineReportFinal.xcresult | 1 | 0 | Cancellation and acknowledged withdrawal on Tata QA after adding the exact report timestamp to the request. |
| extraWalletPersistenceFinal.xcresult | 4 | 0 | Reopened the original wallet, checked final hosted moderation entry points, Studio action layout and cold-launch restoration of layered drawings. |
| projectWalletCleanFinal.xcresult | 0 | 1 | A newly assigned isolated bundle ID had no active local catalog during a standalone UI-test launch. Buy stayed unavailable before checkout. |
| projectWalletFinal.xcresult | 1 | 0 | The shared project checkout test, including both cancellation paths, interruption at the first native success alert, seven verified increments and a final cold launch. |
| projectWalletCleanActivated.xcresult | 1 | 0 | Empty ledger, activated Xcode catalog, seven native purchases, first-purchase interruption, two cancellation paths and persisted balance. |

The app tests stopped at the share sheet. The database withdrawal policy was exercised locally. Apple Sandbox, production payments, physical camera hardware and two-device message delivery were outside this retest.
